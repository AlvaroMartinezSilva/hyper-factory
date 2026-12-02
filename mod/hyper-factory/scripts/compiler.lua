-- Factory compiler: turns built machines into a serializable plan, and a plan into the engine's compiled form.
-- Fail closed (ADR-002): anything that cannot be simulated exactly is rejected with a readable reason.
-- Machine speed, productivity and consumption are read from the live entities, so modules and beacons
-- (including Pyanodons machines that only run with a module, see docs/PY_MODULE_CENSUS.md) are exact.

local engine = require("scripts.engine")
local P = require("scripts.power")
local PT = require("scripts.pytech")

local C = {}
C.PLAN_VERSION = 1

function C.key(name, quality) return name .. "/" .. (quality or "normal") end
-- Fluids use the pseudo-quality "fluid", so an item and a fluid with the same name never collide.
-- A fluid made at a temperature its consumers reject gets its own key, "name#temperature/fluid".
function C.split(key)
  local name, quality = key:match("^(.*)/([^/]+)$")
  if quality == "fluid" then name = name:gsub("#.*$", "") end
  return name, quality
end
function C.fkey(name) return name .. "/fluid" end
function C.is_fluid(key) return key:sub(-6) == "/fluid" end
-- Heat is an ingredient counted in joules, taken from the heat port.
C.HEAT = "heat/heat"
C.MAX_FLUID_PORTS = 12   -- the large building; each building checks its own limit (scripts/sizes.lua)

local function qname(q)
  if q == nil then return "normal" end
  if type(q) == "string" then return q end
  return q.name
end

local function add_item(list, index, name, quality, count)
  if count <= 0 then return end
  local k = C.key(name, quality)
  local i = index[k]
  if i then list[i].count = list[i].count + count
  else
    list[#list + 1] = { name = name, quality = quality, count = count }
    index[k] = #list
  end
end

-- A machine's module effects as the engine applies them (modules, beacons, base effect; no research).
local function effects_of(e)
  local ok, eff = pcall(function() return e.effects end)
  local fx = {}
  for _, k in ipairs(PT.FIELDS) do fx[k] = ok and eff and eff[k] or 0 end
  return fx
end

local function fx_key(fx)
  return string.format("%.6f|%.6f|%.6f|%.6f|%.6f", fx.speed, fx.productivity, fx.consumption, fx.pollution, fx.quality)
end

local function placing_item(entity)
  local items = entity.prototype.items_to_place_this
  if items and items[1] then return items[1].name, items[1].count or 1 end
  return nil
end

local function spoils(name)
  local item = prototypes.item[name]
  if not item then return false end
  local ok, ticks = pcall(function() return item.get_spoil_ticks() end)
  return ok and ticks and ticks > 0
end

-- Recipe checks shared by compile and rebuild. Returns an error string or nil.
local function check_recipe(recipe)
  for _, ing in pairs(recipe.ingredients) do
    if ing.type ~= "item" and ing.type ~= "fluid" then return "uses " .. tostring(ing.type) .. " " .. ing.name .. " (not supported)" end
  end
  for _, p in pairs(recipe.products) do
    if p.type ~= "item" and p.type ~= "fluid" then return "produces " .. (p.type or "?") .. " " .. p.name .. " (only items and fluids are supported)" end
    -- Spoilable items are allowed: inside the factory buffers they do not age (owner's rule, see
    -- POC_SPOILAGE.md); in the ports they are real items and spoil normally.
  end
  return nil
end

-- Fluids held in an entity's fluid boxes, with temperatures (indices are probed until the API refuses).
local function entity_fluids(e)
  local list = {}
  for i = 1, 32 do
    local ok, fl = pcall(e.get_fluid, i)
    if not ok then break end
    if fl then list[#list + 1] = fl end
  end
  return list
end

local function fluid_temp(e, name)
  local best
  for _, fl in ipairs(entity_fluids(e)) do
    if fl.name == name then best = math.max(best or -math.huge, fl.temperature) end
  end
  return best
end

-- The fluid a fluid-powered machine runs on and the energy one unit gives (before effectivity).
-- Returns name, joules_per_unit or nil, nil, error.
local function fluid_fuel(e, fsrc, recipe)
  local name
  local fb = fsrc.fluid_box
  if fb and fb.filter then name = fb.filter.name end
  if not name then
    -- Unfiltered fuel box (Py smelters, glassworks, steel furnace): the fuel fluid it holds now,
    -- recognised as a fluid with a fuel value that is not one of the recipe's own ingredients.
    local own = {}
    for _, ing in pairs(recipe and prototypes.recipe[recipe.name].ingredients or {}) do own[ing.name] = true end
    for _, fl in ipairs(entity_fluids(e)) do
      local fp = prototypes.fluid[fl.name]
      if not own[fl.name] and fp and (fp.fuel_value or 0) > 0 then name = fl.name break end
    end
  end
  if not name then return nil, nil, "has no fuel fluid; fill it once so the factory knows what to burn" end
  local fp = prototypes.fluid[name]
  if fsrc.burns_fluid then
    if not ((fp.fuel_value or 0) > 0) then return nil, nil, "burns " .. name .. ", which has no fuel value" end
    return name, fp.fuel_value
  end
  -- Heat from the fluid's temperature above its default.
  local t = fluid_temp(e, name)
  if not t then return nil, nil, "has no " .. name .. " in it; fill it once so the factory knows its temperature" end
  local unit = (t - fp.default_temperature) * (fp.heat_capacity or 0)
  if unit <= 0 then return nil, nil, name .. " at " .. t .. " degrees gives no energy" end
  return name, unit
end

-- Quality of each product of a craft at recipe quality `base` with quality effect `effect`, as expected
-- fractions: { [quality name] = share }. A craft is upgraded one level with chance effect * next_probability,
-- then each further level with the reached quality's chain_probability, never past a quality the force has
-- not unlocked. A negative effect counts as 0, the default lower limit of crafting machines.
function C.quality_spread(base, effect, unlocked)
  local q = prototypes.quality[base]
  local spread = {}
  if not q then spread[base] = 1 return spread end
  local function open(x) return x and (not unlocked or unlocked(x.name)) end
  local up = (effect > 0 and open(q.next)) and math.min(1, effect * (q.next_probability or 0)) or 0
  spread[base] = 1 - up
  local mass, cur = up, q.next
  while mass > 1e-12 and cur do
    local chain = open(cur.next) and math.min(1, cur.chain_probability or cur.next_probability or 0) or 0
    spread[cur.name] = (spread[cur.name] or 0) + mass * (1 - chain)
    mass = mass * chain
    cur = chain > 0 and cur.next or nil
  end
  return spread
end

-- Mining: a drill's cycle is a pseudo recipe built from the resource prototype (steps carry `mining = resource`).
-- The deposit is treated as inexhaustible (like Super Factory's virtual deposit); infinite resources (oil) are refused.
C.MINE = "mine:"
function C.mining_recipe(resource_name)
  local r = prototypes.entity[resource_name]
  if not (r and r.type == "resource" and not r.infinite_resource) then return nil end
  local mine = r.mineable_properties
  if not (mine and mine.minable and mine.products and #mine.products > 0 and (mine.mining_time or 0) > 0.001) then return nil end
  local ings = {}
  if mine.required_fluid then ings[1] = { type = "fluid", name = mine.required_fluid, amount = mine.fluid_amount or 0 } end
  return { name = C.MINE .. resource_name, energy = mine.mining_time, ingredients = ings, products = mine.products,
           maximum_productivity = math.huge, emissions_multiplier = 1 }
end

-- Pumping: an offshore pump's cycle is a pseudo recipe like Factory Planner's ("impostor-<fluid>-pumped"): one second,
-- 60 units of the fluid, no ingredients; the pump's pumping speed (units per tick) is its crafting speed.
-- Water and other tile fluids are inexhaustible. Steps carry `pumping = fluid`.
C.PUMP = "pump:"
function C.pumping_recipe(fluid_name)
  local fp = prototypes.fluid[fluid_name]
  if not fp then return nil end
  return { name = C.PUMP .. fluid_name, energy = 1, ingredients = {},
           products = { { type = "fluid", name = fluid_name, amount = 60, temperature = fp.default_temperature } },
           maximum_productivity = math.huge, emissions_multiplier = 1 }
end

local function blank_step(recipe, mining, proto, productivity, cons)
  return { recipe = recipe, mining = mining, productivity = productivity, consumption = cons, speed = 0, power = 0, drain = 0,
           progress = 0, machines = {}, count = 0, pollution_per_joule = {}, fuel_power = 0, pollution_per_tick = {} }
end

-- Research: a lab's cycle is one research unit, a pseudo recipe like Factory Planner's research lines
-- ("impostor-research-<packs>-<ticks>"): the packs of one unit as ingredients (already divided by their science
-- capacity), the unit time as craft time, no product. The factory feeds the units to the force's current research
-- when that research costs exactly this (F.update); otherwise the labs wait and keep their packs.
-- Steps carry `lab = { ingredients = { { name, amount } }, time = seconds }`.
C.RESEARCH = "research:"
function C.lab_recipe(lab)
  local ings, names = {}, {}
  for _, i in ipairs(lab.ingredients) do
    if not prototypes.item[i.name] then return nil end
    ings[#ings + 1] = { type = "item", name = i.name, amount = i.amount }
    names[#names + 1] = i.name
  end
  if #ings == 0 or not (lab.time and lab.time > 0) then return nil end
  return { name = C.RESEARCH .. table.concat(names, "+") .. "@" .. lab.time, energy = lab.time, ingredients = ings,
           products = {}, maximum_productivity = math.huge, emissions_multiplier = 1 }
end

--- The cost of one unit of a technology as a lab step describes it, or nil when it uses no packs.
function C.tech_unit(tech)
  local ings = {}
  for _, i in ipairs(tech.research_unit_ingredients or {}) do
    local p = prototypes.item[i.name]
    if not p then return nil end
    local ok, cap = pcall(function() return p.get_durability("normal") end)
    if not (ok and cap) then cap = (p.science_capacity or 1) * (prototypes.quality.normal.science_capacity_multiplier or 1) end
    ings[#ings + 1] = { name = i.name, amount = i.amount / math.max(cap, 1e-9) }
  end
  if #ings == 0 then return nil end
  return { ingredients = ings, time = (tech.research_unit_energy or 0) / 60 }
end

--- Whether the step's unit cost is the same as a technology's (names, amounts and unit time).
function C.lab_matches(lab, tech)
  local u = tech and C.tech_unit(tech)
  if not u or #u.ingredients ~= #lab.ingredients or math.abs(u.time - lab.time) > 1e-6 then return false end
  local want = {}
  for _, i in ipairs(lab.ingredients) do want[i.name] = i.amount end
  for _, i in ipairs(u.ingredients) do
    if not want[i.name] or math.abs(want[i.name] - i.amount) > 1e-6 * math.max(1, i.amount) then return false end
  end
  return true
end

--- The recipe (or mining/pumping/research pseudo recipe) a plan step runs.
function C.step_recipe(s)
  if s.lab then return C.lab_recipe(s.lab) end
  if s.mining then return C.mining_recipe(s.mining) end
  if s.pumping then return C.pumping_recipe(s.pumping) end
  return prototypes.recipe[s.recipe]
end

--- How a plan step is written in chat text.
function C.step_tag(s)
  if s.mining then return "[entity=" .. s.mining .. "]" end
  if s.pumping then return "[fluid=" .. s.pumping .. "]" end
  if s.lab then return "[entity=" .. tostring(s.machine) .. "]" end
  return "[recipe=" .. s.recipe .. "]"
end

--- Whether an item's fuel categories (an array or a set, depending on the API version) include one the burner accepts.
function C.fuel_fits(item, burner)
  local cats, own = burner.fuel_categories, item.fuel_categories
  if not (cats and own) then return false end
  for k, v in pairs(own) do
    if cats[type(v) == "string" and v or k] then return true end
  end
  return false
end

--- The fuel a burner machine gets when the player picks none: coal, then wood, else the first allowed fuel.
function C.default_fuel(proto)
  local burner = proto.burner_prototype
  if not burner then return nil end
  local cats = burner.fuel_categories or {}
  local function ok(name)
    local item = prototypes.item[name]
    return item and C.fuel_fits(item, burner) and (item.fuel_value or 0) > 0
  end
  for _, name in ipairs({ "coal", "wood", "solid-fuel" }) do if ok(name) then return name end end
  local best
  for name in pairs(prototypes.item) do if ok(name) and (not best or name < best) then best = name end end
  return best
end

-- Add one machine's energy to a step. Electric and burner machines only. Returns an error string or nil.
local function add_energy(s, proto, fuel, cons, pbonus, rmult)
  local elec, burner = proto.electric_energy_source_prototype, proto.burner_prototype
  local usage = (proto.energy_usage or 0) * math.max(0.2, 1 + cons)
  local pmult = (rmult or 1) * math.max(0.2, 1 + pbonus)
  if elec then
    for pollutant, perj in pairs(elec.emissions_per_joule or {}) do
      s.pollution_per_joule[pollutant] = ((s.pollution_per_joule[pollutant] or 0) * s.power + perj * pmult * usage) / math.max(1e-12, s.power + usage)
    end
    s.power = s.power + usage
    s.drain = s.drain + (elec.drain or 0)
  elseif burner then
    local fi = fuel and prototypes.item[fuel]
    if not fi then return "needs a fuel" end
    if not ((fi.fuel_value or 0) > 0) then return "cannot burn " .. fuel .. " (no fuel value)" end
    if not C.fuel_fits(fi, burner) then return "cannot burn " .. fuel .. " (wrong fuel category)" end
    s.fuel = fuel
    s.fuel_power = s.fuel_power + usage / math.max(1e-9, burner.effectivity or 1)
    for pollutant, perj in pairs(burner.emissions_per_joule or {}) do
      s.pollution_per_tick[pollutant] = (s.pollution_per_tick[pollutant] or 0) + perj * pmult * usage
    end
  else
    return "has an energy source the factory cannot supply (only electric and burner machines)"
  end
  return nil
end

--- One mining drill's contribution (added to `into` when given). opts: speed, productivity, consumption, pollution_bonus.
-- Returns the step, or nil and a reason.
function C.drill_step(proto, resource, fuel, opts, into)
  opts = opts or {}
  local res = prototypes.entity[resource]
  if not res then return nil, "unknown resource " .. tostring(resource) end
  local rr = C.mining_recipe(resource)
  if not rr then return nil, resource .. " cannot be mined by a factory (infinite or not minable)" end
  if not (proto.resource_categories and proto.resource_categories[res.resource_category]) then
    return nil, "cannot mine " .. resource
  end
  if rr.ingredients[1] and #(proto.fluidbox_prototypes or {}) == 0 then
    return nil, "cannot mine " .. resource .. " (it needs " .. rr.ingredients[1].name .. " and this drill has no fluid input)"
  end
  local cons = opts.consumption or 0
  local s = into or blank_step(C.MINE .. resource, resource, proto, opts.productivity or 0, cons)
  local err = add_energy(s, proto, fuel, cons, opts.pollution_bonus or 0, 1)
  if err then return nil, err end
  s.speed = s.speed + (opts.speed or proto.mining_speed or 0)
  s.count = s.count + 1
  s.machines[proto.name] = (s.machines[proto.name] or 0) + 1
  return s
end

--- One lab's contribution (added to `into` when given). opts: speed (bonus), consumption, productivity, pollution_bonus.
function C.lab_step(proto, quality, lab, fuel, opts, into)
  opts = opts or {}
  if proto.type ~= "lab" then return nil, proto.name .. " is not a lab" end
  if not C.lab_recipe(lab) then return nil, "unknown research pack or time" end
  local cons = opts.consumption or 0
  local s = into or blank_step(C.RESEARCH .. "lab", nil, proto, 0, cons)
  s.lab = lab
  s.lab_prod = opts.productivity or 0   -- module productivity: more research progress per unit
  local err = add_energy(s, proto, fuel, cons, opts.pollution_bonus or 0, 1)
  if err then return nil, err end
  s.speed = s.speed + (proto.get_researching_speed(quality) or 0) * math.max(0.2, 1 + (opts.speed or 0))
  s.count = s.count + 1
  s.machines[proto.name] = (s.machines[proto.name] or 0) + 1
  if s.speed <= 0 then return nil, "has no researching speed" end
  return s
end

--- The fluid an offshore pump gives: its fixed fluid, else the one asked for (a fluid tile it stands on).
function C.pump_fluid(proto)
  local fb = proto.fluidbox_prototypes and proto.fluidbox_prototypes[1]
  return fb and fb.filter and fb.filter.name or nil
end

--- One offshore pump's contribution (added to `into` when given). opts: speed (per tick), consumption, pollution_bonus.
-- Returns the step, or nil and a reason.
function C.pump_step(proto, quality, fluid, fuel, opts, into)
  opts = opts or {}
  local fixed = C.pump_fluid(proto)
  fluid = fixed or fluid
  if not fluid then return nil, "choose the fluid to pump" end
  if not C.pumping_recipe(fluid) then return nil, "unknown fluid " .. tostring(fluid) end
  if fixed and opts.fluid and opts.fluid ~= fixed then return nil, "only pumps " .. fixed end
  local cons = opts.consumption or 0
  local s = into or blank_step(C.PUMP .. fluid, nil, proto, 0, cons)
  s.pumping = fluid
  if proto.electric_energy_source_prototype or proto.burner_prototype then
    local err = add_energy(s, proto, fuel, cons, opts.pollution_bonus or 0, 1)
    if err then return nil, err end
  elseif not proto.void_energy_source_prototype then
    return nil, "has an energy source the factory cannot supply (only electric, burner and no-energy pumps)"
  end
  s.speed = s.speed + (opts.speed or proto.get_pumping_speed(quality) or 0)
  s.count = s.count + 1
  s.machines[proto.name] = (s.machines[proto.name] or 0) + 1
  if s.speed <= 0 then return nil, "has no pumping speed" end
  return s
end

--- One crafting machine's contribution from its prototype alone (no modules). Returns the step, or nil and a reason.
function C.crafter_step(proto, quality, recipe_name, fuel, force)
  local rproto = prototypes.recipe[recipe_name]
  if not rproto then return nil, "unknown recipe " .. tostring(recipe_name) end
  local fits = false
  for _, category in ipairs(rproto.categories or {}) do
    if proto.crafting_categories and proto.crafting_categories[category] then fits = true break end
  end
  if not fits then return nil, "cannot craft " .. recipe_name end
  local bad = check_recipe(rproto)
  if bad then return nil, "recipe " .. recipe_name .. " " .. bad end
  local prod = 0
  local rec = force and force.valid and force.recipes[recipe_name]
  if rec then prod = math.min(rec.productivity_bonus or 0, rproto.maximum_productivity or math.huge) end
  local s = blank_step(recipe_name, nil, proto, prod, 0)
  local err = add_energy(s, proto, fuel, 0, 0, rproto.emissions_multiplier or 1)
  if err then return nil, err end
  s.speed = proto.get_crafting_speed(quality) or 0
  s.count = 1
  s.machines[proto.name] = 1
  if (s.speed or 0) <= 0 then return nil, "has no crafting speed" end
  return s
end

--- Compile a set of entities (assembling machines, furnaces, beacons) of one force.
-- Returns plan, nil on success; nil, { errors } on failure. Does not change the world.
function C.compile_entities(entities, force)
  local errors = {}
  local function fail(entity, msg)
    if #errors < 20 then
      errors[#errors + 1] = (entity and entity.valid and (entity.name .. " at " .. math.floor(entity.position.x) .. "," .. math.floor(entity.position.y) .. ": ") or "") .. msg
    end
  end

  local selected, machines, beacons, powers, drills, pumps = {}, {}, {}, {}, {}, {}
  for _, e in pairs(entities) do
    if e.valid and e.force == force then
      if e.type == "offshore-pump" then
        pumps[#pumps + 1] = e
        selected[e.unit_number] = true
      elseif e.type == "mining-drill" then
        drills[#drills + 1] = e
        selected[e.unit_number] = true
      elseif e.type == "assembling-machine" or e.type == "furnace" then
        machines[#machines + 1] = e
        selected[e.unit_number] = true
      elseif e.type == "beacon" then
        beacons[#beacons + 1] = e
        selected[e.unit_number] = true
      elseif P.wanted(e) then
        powers[#powers + 1] = e
        selected[e.unit_number] = true
      end
    end
  end
  if #machines == 0 and #powers == 0 and #drills == 0 and #pumps == 0 then return nil, { "no assembling machines, furnaces, mining drills, offshore pumps or power equipment selected" } end
  table.sort(pumps, function(a, b) return a.unit_number < b.unit_number end)
  table.sort(machines, function(a, b) return a.unit_number < b.unit_number end)
  table.sort(drills, function(a, b) return a.unit_number < b.unit_number end)
  table.sort(beacons, function(a, b) return a.unit_number < b.unit_number end)
  table.sort(powers, function(a, b) return a.unit_number < b.unit_number end)

  local steps, step_index = {}, {}
  local escrow, escrow_index = {}, {}
  local contents, contents_index = {}, {}
  local beacon_power = 0
  local drill_count = 0

  for _, e in ipairs(machines) do
    local proto = e.prototype
    local recipe, rq = e.get_recipe()
    if not recipe and e.type == "furnace" then
      -- An idle furnace keeps the recipe it last smelted.
      local prev = e.previous_recipe
      if prev then
        recipe = type(prev.name) == "string" and prototypes.recipe[prev.name] or prev.name
        rq = prev.quality
      end
    end
    local elec = proto.electric_energy_source_prototype
    local burner = proto.burner_prototype
    local fuel
    if not elec and burner and e.burner then
      -- The fuel it burns now, or the first fuel in its fuel slots: the factory burns the same fuel.
      local cb = e.burner.currently_burning
      if cb then fuel = type(cb.name) == "string" and cb.name or cb.name.name end
      if not fuel and e.burner.inventory then
        for _, c in pairs(e.burner.inventory.get_contents()) do fuel = c.name break end
      end
    end
    local void = not elec and not burner and proto.void_energy_source_prototype
    local fsrc = not elec and not burner and proto.fluid_energy_source_prototype
    local ffuel, funit, fbad
    if fsrc then ffuel, funit, fbad = fluid_fuel(e, fsrc, recipe) end
    local hsrc = not elec and not burner and not void and not fsrc and proto.heat_energy_source_prototype
    local item, item_count = placing_item(e)
    if not elec and not burner and not void and not fsrc and not hsrc then fail(e, "has an energy source the factory cannot supply")
    elseif fsrc and fbad then fail(e, fbad)
    elseif burner and not elec and not fuel then fail(e, "has no fuel; put fuel in it once so the factory knows what to burn")
    elseif fuel and not ((prototypes.item[fuel].fuel_value or 0) > 0) then fail(e, "burns " .. fuel .. ", which has no fuel value")
    elseif not recipe then fail(e, "has no active recipe" .. (e.type == "furnace" and " (let it smelt once first)" or ""))
    elseif not item then fail(e, "cannot be placed from an item, so it cannot be returned")
    else
      local rproto = prototypes.recipe[recipe.name]
      local bad = check_recipe(rproto)
      if bad then fail(e, "recipe " .. recipe.name .. " " .. bad) end
      -- Pyanodons farms and breeders have base_effect.speed = -1: without their creature module the speed is
      -- about 0.01% of nominal, not exactly 0 (measured 0.00005 on rc-mk01). Treat < 1% as stopped.
      local nominal = proto.get_crafting_speed(e.quality) or 0
      if (e.crafting_speed or 0) < nominal * 0.01 then
        fail(e, string.format("is effectively stopped (speed %.5f of %.2f). Pyanodons farms and breeders need their creature module", e.crafting_speed or 0, nominal))
      end
      local modules = e.get_inventory(defines.inventory.crafter_modules)
      -- Quality effect of modules and beacons together, as the machine receives it.
      local qeffect = math.max(0, (e.effects and e.effects.quality) or 0)
      local rqn = qname(rq)
      for _, b in pairs(e.get_beacons() or {}) do
        if not selected[b.unit_number] then
          if placing_item(b) then
            fail(e, "is affected by a beacon outside the selection; select that beacon too")
          end
          -- Script beacons without an item (for example Pyanodons TURD hidden beacons) are part of the
          -- machine's researched state; their effect is already in crafting_speed and costs nothing.
        end
      end
      if not bad then
        local prod = math.min(e.productivity_bonus or 0, rproto.maximum_productivity or math.huge)
        local cons = e.consumption_bonus or 0
        -- The machine's own effects (modules, beacons, base effect, Pyanodons TURD) without research, so later
        -- research and TURD choices can be applied to the plan (C.effective).
        local fx = effects_of(e)
        local skey = e.name .. "|" .. recipe.name .. "|" .. string.format("%.6f", prod) .. "|" .. string.format("%.6f", cons) .. "|" .. (fuel or "")
          .. "|" .. (ffuel or "") .. "|" .. (funit and string.format("%.3f", funit) or "")
          .. "|" .. rqn .. "|" .. string.format("%.4f", qeffect) .. "|" .. (hsrc and "heat" or "") .. "|" .. fx_key(fx)
        local s = steps[step_index[skey] or 0]
        if not s then
          s = { recipe = recipe.name, quality = rqn ~= "normal" and rqn or nil, quality_effect = qeffect > 0 and qeffect or nil,
                productivity = prod, consumption = cons, speed = 0, power = 0, drain = 0,
                progress = 0, machines = {}, count = 0, pollution_per_joule = {},
                fuel = fuel, fuel_power = 0, pollution_per_tick = {},
                fuel_fluid = ffuel, fuel_unit = funit, fuel_min_temp = fsrc and not fsrc.burns_fluid and ffuel and fluid_temp(e, ffuel) or nil,
                machine = e.name, fx = fx, turd = PT.live_effects(force, e.name) }
          steps[#steps + 1] = s
          step_index[skey] = #steps
        end
        local usage = (proto.energy_usage or 0) * math.max(0.2, 1 + cons)
        local pmult = (rproto.emissions_multiplier or 1) * math.max(0.2, 1 + (e.pollution_bonus or 0))
        if elec then
          for pollutant, perj in pairs(elec.emissions_per_joule or {}) do
            -- weighted by this machine's share of the step's working power
            s.pollution_per_joule[pollutant] = ((s.pollution_per_joule[pollutant] or 0) * s.power + perj * pmult * usage) / math.max(1e-12, s.power + usage)
          end
          s.power = s.power + usage
          s.drain = s.drain + (elec.drain or 0)
        elseif void then
          -- Void energy (Py cooling towers, sinkholes, bioport): the machine needs no energy at all.
        elseif hsrc then
          -- Heat (Py electric furnace): joules from the factory's heat port, which must stay at least as hot
          -- as the machine's minimum working temperature.
          s.heat_power = (s.heat_power or 0) + usage
          s.heat_min = math.max(s.heat_min or -math.huge, hsrc.min_working_temperature or 15)
          for pollutant, perj in pairs(hsrc.emissions_per_joule or {}) do
            s.pollution_per_tick[pollutant] = (s.pollution_per_tick[pollutant] or 0) + perj * pmult * usage
          end
        elseif fsrc then
          -- Fluid energy: burned (fuel value) or used for its heat (temperature above default).
          s.fuel_power = s.fuel_power + usage / math.max(1e-9, fsrc.effectivity or 1)
          for pollutant, perj in pairs(fsrc.emissions_per_joule or {}) do
            s.pollution_per_tick[pollutant] = (s.pollution_per_tick[pollutant] or 0) + perj * pmult * usage
          end
        else
          -- Burner: fuel energy = machine energy / effectivity; pollution per tick of full-speed work.
          s.fuel_power = s.fuel_power + usage / math.max(1e-9, burner.effectivity or 1)
          for pollutant, perj in pairs(burner.emissions_per_joule or {}) do
            s.pollution_per_tick[pollutant] = (s.pollution_per_tick[pollutant] or 0) + perj * pmult * usage
          end
          for _, inv in ipairs({ e.burner.inventory, e.burner.burnt_result_inventory }) do
            if inv then
              for _, c in pairs(inv.get_contents()) do add_item(contents, contents_index, c.name, c.quality, c.count) end
            end
          end
        end
        s.speed = s.speed + e.crafting_speed
        s.progress = s.progress + (e.crafting_progress or 0)
        s.count = s.count + 1
        s.machines[e.name] = (s.machines[e.name] or 0) + 1
        add_item(escrow, escrow_index, item, qname(e.quality), item_count)
        if modules then
          s.modules = s.modules or {}
          for _, c in pairs(modules.get_contents()) do
            add_item(escrow, escrow_index, c.name, c.quality, c.count)
            local mk = C.key(c.name, qname(c.quality))
            s.modules[mk] = (s.modules[mk] or 0) + c.count
          end
        end
        for _, inv_id in ipairs({ defines.inventory.crafter_input, defines.inventory.crafter_output }) do
          local inv = e.get_inventory(inv_id)
          if inv then
            for slot = 1, #inv do
              local st = inv[slot]
              if st.valid_for_read then
                if spoils(st.name) then
                  -- Keep freshness: moving items must never make them fresher.
                  contents[#contents + 1] = { name = st.name, quality = st.quality.name, count = st.count, spoil_percent = st.spoil_percent }
                else
                  add_item(contents, contents_index, st.name, st.quality.name, st.count)
                end
              end
            end
          end
        end
      end
    end
  end

  -- Mining drills: the resource under the drill, its speed and bonuses as the live entity has them.
  for _, e in ipairs(drills) do
    local proto = e.prototype
    local target = e.mining_target
    local rname = target and target.valid and target.type == "resource" and target.name
    local item, item_count = placing_item(e)
    if not rname then fail(e, "is not mining a resource")
    elseif not item then fail(e, "cannot be placed from an item, so it cannot be returned")
    else
      local fuel
      if proto.burner_prototype and e.burner then
        local cb = e.burner.currently_burning
        if cb then fuel = type(cb.name) == "string" and cb.name or cb.name.name end
        if not fuel and e.burner.inventory then
          for _, c in pairs(e.burner.inventory.get_contents()) do fuel = c.name break end
        end
        fuel = fuel or C.default_fuel(proto)
      end
      local eff = e.effects or {}
      local qn = qname(e.quality)
      local prod = (eff.productivity or 0) + (force.valid and force.mining_drill_productivity_bonus or 0)
      local cons = eff.consumption or 0
      local speed = (proto.mining_speed or 0) * math.max(0.2, 1 + (eff.speed or 0))
      local okb, beacons_of = pcall(e.get_beacons)
      for _, b in pairs(okb and beacons_of or {}) do
        if not selected[b.unit_number] and placing_item(b) then fail(e, "is affected by a beacon outside the selection; select that beacon too") end
      end
      local fx = effects_of(e)
      local skey = "drill|" .. proto.name .. "|" .. qn .. "|" .. rname .. "|" .. (fuel or "") .. "|" .. string.format("%.6f|%.6f|%.6f", prod, cons, speed)
        .. "|" .. fx_key(fx)
      local s = steps[step_index[skey] or 0]
      local step, err = C.drill_step(proto, rname, fuel, { speed = speed, productivity = prod, consumption = cons,
        pollution_bonus = eff.pollution or 0 }, s)
      if not step then fail(e, err)
      else
        if not s then
          step.machine, step.fx, step.turd = proto.name, fx, PT.live_effects(force, proto.name)
          steps[#steps + 1] = step; step_index[skey] = #steps
        end
        drill_count = drill_count + 1
        add_item(escrow, escrow_index, item, qn, item_count)
        local okm, mods = pcall(e.get_module_inventory)
        if okm and mods then
          for _, c in pairs(mods.get_contents()) do add_item(escrow, escrow_index, c.name, c.quality, c.count) end
        end
        if proto.burner_prototype and e.burner then
          for _, inv in ipairs({ e.burner.inventory, e.burner.burnt_result_inventory }) do
            if inv then for _, c in pairs(inv.get_contents()) do add_item(contents, contents_index, c.name, c.quality, c.count) end end
          end
        end
      end
    end
  end

  -- Offshore pumps: the fixed fluid, or the fluid the pump holds (it stands on a fluid tile).
  for _, e in ipairs(pumps) do
    local proto = e.prototype
    local item, item_count = placing_item(e)
    local fluid = C.pump_fluid(proto)
    if not fluid then
      local fl = entity_fluids(e)[1]
      fluid = fl and fl.name
    end
    local fuel
    if proto.burner_prototype and e.burner then
      local cb = e.burner.currently_burning
      if cb then fuel = type(cb.name) == "string" and cb.name or cb.name.name end
      if not fuel and e.burner.inventory then
        for _, c in pairs(e.burner.inventory.get_contents()) do fuel = c.name break end
      end
      fuel = fuel or C.default_fuel(proto)
    end
    local qn = qname(e.quality)
    local eff = e.effects or {}
    if not item then fail(e, "cannot be placed from an item, so it cannot be returned")
    elseif not fluid then fail(e, "has no fluid yet; let it pump once so the factory knows which fluid it gives")
    else
      local skey = "pump|" .. proto.name .. "|" .. qn .. "|" .. fluid .. "|" .. (fuel or "")
      local s = steps[step_index[skey] or 0]
      local step, err = C.pump_step(proto, e.quality, fluid, fuel, { speed = proto.get_pumping_speed(e.quality), consumption = eff.consumption or 0,
        pollution_bonus = eff.pollution or 0 }, s)
      if not step then fail(e, err)
      else
        if not s then
          step.machine, step.fx, step.turd = proto.name, effects_of(e), PT.live_effects(force, proto.name)
          steps[#steps + 1] = step; step_index[skey] = #steps
        end
        drill_count = drill_count + 1
        add_item(escrow, escrow_index, item, qn, item_count)
        if proto.burner_prototype and e.burner then
          for _, inv in ipairs({ e.burner.inventory, e.burner.burnt_result_inventory }) do
            if inv then for _, c in pairs(inv.get_contents()) do add_item(contents, contents_index, c.name, c.quality, c.count) end end
          end
        end
      end
    end
  end

  for _, b in ipairs(beacons) do
    local item, item_count = placing_item(b)
    local elec = b.prototype.electric_energy_source_prototype
    if not item then fail(b, "cannot be placed from an item")
    elseif not elec then fail(b, "does not run on electricity")
    else
      add_item(escrow, escrow_index, item, qname(b.quality), item_count)
      local mods = b.get_inventory(defines.inventory.beacon_modules)
      if mods then
        for _, c in pairs(mods.get_contents()) do
          add_item(escrow, escrow_index, c.name, c.quality, c.count)
        end
      end
      beacon_power = beacon_power + (b.prototype.energy_usage or 0) + (elec.drain or 0)
    end
  end

  -- Power equipment: solar and wind panels, accumulators, boilers, turbines, burner generators.
  local power, power_index = {}, {}
  for _, e in ipairs(powers) do
    local spec = { name = e.name, quality = qname(e.quality), count = 1 }
    local item, item_count = placing_item(e)
    local fixed = e.type == "electric-energy-interface" and P.fixed_output(e.prototype, e.quality)
    if not item then
      fail(e, "cannot be placed from an item, so it cannot be returned")
    elseif fixed and math.abs((e.power_production or 0) - fixed) > 1e-9 * fixed then
      -- Another mod set this interface's output by script; the factory could not follow it.
      fail(e, string.format("makes %.0f W instead of its fixed %.0f W (set by a script), so it cannot be simulated",
        (e.power_production or 0) * 60, fixed * 60))
    else
      local proto = e.prototype
      if e.burner then
        -- The fuel it burns now, or the first fuel in its fuel slots (like a burner machine).
        local cb = e.burner.currently_burning
        if cb then spec.fuel = type(cb.name) == "string" and cb.name or cb.name.name end
        if not spec.fuel and e.burner.inventory then
          for _, c in pairs(e.burner.inventory.get_contents()) do spec.fuel = c.name break end
        end
        for _, inv in ipairs({ e.burner.inventory, e.burner.burnt_result_inventory }) do
          if inv then
            for _, c in pairs(inv.get_contents()) do add_item(contents, contents_index, c.name, c.quality, c.count) end
          end
        end
      end
      local fsrc = proto.fluid_energy_source_prototype
      if (e.type == "generator" and proto.burns_fluid) or (e.type == "boiler" and fsrc and fsrc.burns_fluid) then
        for _, fl in ipairs(entity_fluids(e)) do
          local fp = prototypes.fluid[fl.name]
          if fp and (fp.fuel_value or 0) > 0 then spec.fuel_fluid = fl.name break end
        end
      end
      local k = spec.name .. "|" .. spec.quality .. "|" .. (spec.fuel or "") .. "|" .. (spec.fuel_fluid or "")
      if power_index[k] then power[power_index[k]].count = power[power_index[k]].count + 1
      else power[#power + 1] = spec; power_index[k] = #power end
      add_item(escrow, escrow_index, item, qname(e.quality), item_count)
    end
  end

  if #errors > 0 then return nil, errors end
  local plan = {
    version = C.PLAN_VERSION,
    steps = steps,
    power = #power > 0 and power or nil,
    beacon_power = beacon_power,
    escrow = escrow,
    contents = contents,
    machine_count = #machines + drill_count,
    beacon_count = #beacons,
    power_count = #powers,
  }
  local _, err = C.build(plan, 60, 4, 0, force)
  if err then return nil, { err } end
  return plan, nil
end

--- Build the engine's compiled form from a plan with current prototypes and settings.
-- Returns compiled, nil or nil, error.
-- `force` (optional) caps quality upgrades at the qualities it has unlocked.
local function copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = copy(v) end
  return o
end

C.copy = copy

local SCALED = { "speed", "power", "drain", "fuel_power", "heat_power", "count" }

--- Scale one step to n times its machines (in place). Per-joule pollution and per-craft amounts stay.
function C.scale_step(step, n)
  for _, k in ipairs(SCALED) do if step[k] then step[k] = step[k] * n end end
  step.progress = (step.progress or 0) * n
  for k, v in pairs(step.machines or {}) do step.machines[k] = v * n end
  for k, v in pairs(step.modules or {}) do step.modules[k] = v * n end
  for k, v in pairs(step.pollution_per_tick or {}) do step.pollution_per_tick[k] = v * n end
end

--- A copy of the plan as n identical copies of its machines and beacons (the output multiplier).
function C.scale_plan(plan, n)
  if n == 1 then return plan end
  local out = {}
  for k, v in pairs(plan) do out[k] = v end
  out.steps = {}
  for i, st in ipairs(plan.steps) do
    local c = copy(st)
    C.scale_step(c, n)
    out.steps[i] = c
  end
  out.beacon_power = (plan.beacon_power or 0) * n
  out.machine_count = (plan.machine_count or 0) * n
  out.beacon_count = (plan.beacon_count or 0) * n
  out.power_count = (plan.power_count or 0) * n
  if plan.power then
    out.power = {}
    for i, spec in ipairs(plan.power) do
      local c = copy(spec)
      c.count = c.count * n
      out.power[i] = c
    end
  end
  return out
end

--- A copy of the plan whose lines and power equipment run at a share (0..1] of their machines: sh = { steps = {[i] = share},
-- power = {[i] = share} }. Used while a factory has only some of its machines (partial operation).
function C.scale_partial(plan, sh)
  local out = {}
  for k, v in pairs(plan) do out[k] = v end
  out.steps = {}
  for i, st in ipairs(plan.steps) do
    local share = sh.steps[i] or 1
    if share < 1 then
      local c = copy(st)
      C.scale_step(c, share)
      out.steps[i] = c
    else
      out.steps[i] = st
    end
  end
  if plan.power then
    out.power = {}
    for i, spec in ipairs(plan.power) do
      local c = copy(spec)
      c.count = c.count * (sh.power[i] or 1)
      out.power[i] = c
    end
  end
  return out
end

local function power_key(s) return s.name .. "|" .. (s.quality or "normal") .. "|" .. (s.fuel or "") .. "|" .. (s.fuel_fluid or "") end

local function escrow_add(plan, name, quality, count)
  for _, c in ipairs(plan.escrow) do
    if c.name == name and c.quality == quality then c.count = c.count + count return end
  end
  plan.escrow[#plan.escrow + 1] = { name = name, quality = quality, count = count }
end

--- Add power equipment (a spec { name, quality?, count, fuel?, fuel_fluid? }) to a plan, per copy of the plan.
-- The plan is checked as a whole first: steam turbines need boilers that make their steam, and so on.
-- Changes the plan and its equipment list only on success. Returns true, or nil and a reason.
function C.add_power(plan, spec)
  local s = { name = spec.name, quality = qname(spec.quality), count = math.floor(tonumber(spec.count) or 0),
              fuel = spec.fuel, fuel_fluid = spec.fuel_fluid }
  local _, err = P.check(s)
  if err then return nil, err end
  local list = {}
  local merged = false
  for i, e in ipairs(plan.power or {}) do
    list[i] = copy(e)
    if power_key(e) == power_key(s) then list[i].count = list[i].count + s.count; merged = true end
  end
  if not merged then list[#list + 1] = s end
  local test = {}
  for k, v in pairs(plan) do test[k] = v end
  test.power = list
  local _, berr = C.build(test, 60, 4, 0, nil)
  if berr then return nil, berr end
  local item, per = P.place_item(s.name)
  plan.power = list
  plan.power_count = (plan.power_count or 0) + s.count
  escrow_add(plan, item, s.quality, s.count * (per or 1))
  return true, nil
end

--- Remove power equipment by its index in plan.power. Returns true, or nil and a reason.
function C.remove_power(plan, index)
  local e = plan.power and plan.power[index]
  if not e then return nil, "no such equipment" end
  local list = {}
  for i, x in ipairs(plan.power) do if i ~= index then list[#list + 1] = copy(x) end end
  local test = {}
  for k, v in pairs(plan) do test[k] = v end
  test.power = #list > 0 and list or nil
  local _, berr = C.build(test, 60, 4, 0, nil)
  if berr then return nil, berr end
  local item, per = P.place_item(e.name)
  for _, c in ipairs(plan.escrow) do
    if c.name == item and c.quality == qname(e.quality) then c.count = c.count - e.count * (per or 1) end
  end
  for i = #plan.escrow, 1, -1 do if plan.escrow[i].count <= 0 then table.remove(plan.escrow, i) end end
  plan.power = test.power
  plan.power_count = math.max(0, (plan.power_count or 0) - e.count)
  return true, nil
end

function C.new_plan()
  return { version = C.PLAN_VERSION, steps = {}, beacon_power = 0, escrow = {}, contents = {}, machine_count = 0,
           beacon_count = 0, power_count = 0 }
end

local function place_proto(proto)
  local items = proto.items_to_place_this
  if items and items[1] then return items[1].name, items[1].count or 1 end
  return nil
end

--- Add lines made by hand to a plan, per copy of the plan. spec = { machine, quality?, recipe | resource, count, fuel? }.
-- A mining drill takes a resource, a crafting machine a recipe; a burner machine gets `fuel` or the default fuel.
-- The plan is built as a whole first and changed only on success. Returns true, or nil and a reason.
function C.add_lines(plan, specs, force)
  local added = {}
  for _, spec in ipairs(specs) do
    local n = math.floor(tonumber(spec.count) or 0)
    if n < 1 then return nil, "the count must be at least 1" end
    local proto = spec.machine and prototypes.entity[spec.machine]
    if not proto then return nil, "choose a machine first" end
    local q = qname(spec.quality)
    local item, per = place_proto(proto)
    if not item then return nil, proto.name .. " cannot be placed from an item, so it cannot be returned" end
    local step, err
    if proto.type == "mining-drill" then
      if not spec.resource then return nil, "choose the resource to mine" end
      local opts = { productivity = force and force.valid and force.mining_drill_productivity_bonus or 0 }
      step, err = C.drill_step(proto, spec.resource, spec.fuel or C.default_fuel(proto), opts)
    elseif proto.type == "lab" then
      local tech = spec.research and prototypes.technology[spec.research]
      if not tech then return nil, "choose the technology whose cost the lab works at" end
      local lab = C.tech_unit(tech)
      if not lab then return nil, tech.name .. " costs no science packs" end
      step, err = C.lab_step(proto, q, lab, spec.fuel or C.default_fuel(proto), {})
    elseif proto.type == "offshore-pump" then
      step, err = C.pump_step(proto, q, spec.fluid, spec.fuel or C.default_fuel(proto), { fluid = spec.fluid })
    elseif proto.type == "assembling-machine" or proto.type == "furnace" then
      if not spec.recipe then return nil, "choose the recipe to make" end
      step, err = C.crafter_step(proto, q, spec.recipe, spec.fuel or C.default_fuel(proto), force)
    else
      return nil, proto.name .. " is not a crafting machine, furnace, mining drill, offshore pump or lab"
    end
    if not step then return nil, proto.name .. ": " .. err end
    -- No modules: research and Pyanodons TURD effects are applied when the plan is built (C.effective).
    step.machine, step.fx, step.turd = proto.name, { speed = 0, productivity = 0, consumption = 0, pollution = 0, quality = 0 }, {}
    C.scale_step(step, n)
    step.spec = { machine = proto.name, quality = q, count = n }
    added[#added + 1] = { step = step, item = item, per = per or 1, quality = q, count = n }
  end
  if #added == 0 then return nil, "nothing to add" end
  local steps = {}
  for i, st in ipairs(plan.steps) do steps[i] = st end
  for _, a in ipairs(added) do steps[#steps + 1] = a.step end
  local test = {}
  for k, v in pairs(plan) do test[k] = v end
  test.steps = steps
  local _, berr = C.build(test, 60, 4, 0, force)
  if berr then return nil, berr end
  plan.steps = steps
  for _, a in ipairs(added) do
    escrow_add(plan, a.item, a.quality, a.count * a.per)
    plan.machine_count = (plan.machine_count or 0) + a.count
  end
  return true, nil
end

--- Remove a line that was added by hand (it has a `spec`) by its step index. Returns true, or nil and a reason.
--- Change how many machines a line has (n = 0 removes it), for any line: made by hand, captured or imported.
-- Machines and modules scale with it and the plan's equipment list follows. A line whose beacons are shared with
-- other lines cannot be resized: its share of the beacons is not known, so changing it could invent beacon effects.
function C.resize_line(plan, index, n, force)
  local st = plan.steps[index]
  if not st then return nil, "no such line" end
  n = math.floor(tonumber(n) or -1)
  if n < 0 then return nil, "the count must be 0 or more" end
  local old = st.count or 0
  if old <= 0 then return nil, "this line has no machine count" end
  if n == old then return true, nil end
  if (plan.beacon_count or 0) > 0 and not st.beacon_items then
    return nil, "this plan has beacons shared between lines; change the number of machines where it was made (Factory Planner or the built machines)"
  end
  local factor = n / old
  -- Equipment changes, as whole items: machines (by placing item), modules and the line's own beacons.
  local delta = {}
  local function add(name, quality, count) delta[#delta + 1] = { name = name, quality = quality, count = count } end
  local machines = st.machines or { [st.machine or (st.spec and st.spec.machine) or "?"] = old }
  local escrow_q = {}
  for _, c in ipairs(plan.escrow or {}) do escrow_q[c.name] = escrow_q[c.name] or {}; escrow_q[c.name][c.quality] = true end
  for name, v in pairs(machines) do
    local proto = prototypes.entity[name]
    local item, per = proto and place_proto(proto)
    if not item then return nil, name .. " cannot be placed from an item" end
    local q = st.spec and st.spec.quality
    if not q then
      local qs = {}
      for k in pairs(escrow_q[item] or {}) do qs[#qs + 1] = k end
      if #qs ~= 1 then return nil, "cannot tell which quality of " .. item .. " this line uses" end
      q = qs[1]
    end
    local nv = v * factor
    if math.abs(nv - math.floor(nv + 0.5)) > 1e-9 then return nil, "the line's machines do not divide into " .. n end
    add(item, q, (math.floor(nv + 0.5) - v) * (per or 1))
  end
  for k, v in pairs(st.modules or {}) do
    local name, q = C.split(k)
    local nv = v * factor
    if math.abs(nv - math.floor(nv + 0.5)) > 1e-9 then return nil, "the line's modules do not divide into " .. n end
    add(name, q, math.floor(nv + 0.5) - v)
  end
  local new_beacons = 0
  for _, b in ipairs(st.beacon_items or {}) do
    local nb = math.ceil(b.count * factor - 1e-9)
    add(b.name, b.quality, nb - b.count)
    if b.beacon then new_beacons = new_beacons + (nb - b.count) end
  end
  -- Apply to a copy first and check the plan still builds.
  local steps = {}
  for i, x in ipairs(plan.steps) do
    if i ~= index then steps[#steps + 1] = x
    elseif n > 0 then
      local c = copy(x)
      C.scale_step(c, factor)
      c.count = n
      for k, v in pairs(c.machines or {}) do c.machines[k] = math.floor(v + 0.5) end
      for k, v in pairs(c.modules or {}) do c.modules[k] = math.floor(v + 0.5) end
      for _, b in ipairs(c.beacon_items or {}) do b.count = math.ceil(b.count * factor - 1e-9) end
      if c.spec then c.spec.count = n end
      steps[#steps + 1] = c
    end
  end
  local test = {}
  for k, v in pairs(plan) do test[k] = v end
  test.steps = steps
  if #steps > 0 or (plan.power and #plan.power > 0) then
    local _, berr = C.build(test, 60, 4, 0, force)
    if berr then return nil, berr end
  end
  local index_of = {}
  for i, c in ipairs(plan.escrow) do index_of[C.key(c.name, c.quality)] = i end
  for _, d in ipairs(delta) do
    if d.count > 0 then add_item(plan.escrow, index_of, d.name, d.quality, d.count)
    elseif d.count < 0 then
      local i = index_of[C.key(d.name, d.quality)]
      if i then plan.escrow[i].count = plan.escrow[i].count + d.count end
    end
  end
  for i = #plan.escrow, 1, -1 do if plan.escrow[i].count <= 0 then table.remove(plan.escrow, i) end end
  plan.steps = steps
  plan.machine_count = math.max(0, (plan.machine_count or 0) + (n - old))
  if st.beacon_power then plan.beacon_power = math.max(0, (plan.beacon_power or 0) + st.beacon_power * (factor - 1)) end
  plan.beacon_count = math.max(0, (plan.beacon_count or 0) + new_beacons)
  return true, nil
end

function C.remove_line(plan, index, force)
  return C.resize_line(plan, index, 0, force)
end

local function mult(x) return math.max(0.2, 1 + (x or 0)) end

--- A plan step as it runs for this force now. Steps keep the machine's own effects (`fx`: modules, beacons, base
-- effect and the Pyanodons TURD effects that were inside them, `turd`) apart from research, so research finished
-- later (recipe and mining productivity) and TURD choices (module effects, recipe and machine replacements) apply
-- to plans already in factories, as they would to the real machines. Steps from before 0.8.1 keep their numbers.
function C.effective(s, force)
  if not (s.fx and s.machine and force and force.valid) then return s end
  local machine = PT.machine(force, s.machine)
  local a, b = prototypes.entity[s.machine], prototypes.entity[machine]
  if not (a and b) or ((a.electric_energy_source_prototype ~= nil) ~= (b.electric_energy_source_prototype ~= nil))
    or ((a.burner_prototype ~= nil) ~= (b.burner_prototype ~= nil)) then
    machine, b = s.machine, a
  end
  local now, was, new = PT.effects(force, machine), s.turd or {}, {}
  for _, k in ipairs(PT.FIELDS) do new[k] = (s.fx[k] or 0) + (now[k] or 0) - (was[k] or 0) end
  local speed = mult(new.speed) / mult(s.fx.speed)
  local cons = mult(new.consumption) / mult(s.fx.consumption)
  local poll = mult(new.pollution) / mult(s.fx.pollution)
  local c = copy(s)
  if machine ~= s.machine then
    -- A TURD machine replacement: the same machines, rebuilt as the replacement (Pyanodons does that in the world).
    if s.mining then speed = speed * (b.mining_speed or 0) / math.max(1e-9, a.mining_speed or 0)
    elseif s.lab then speed = speed * (b.get_researching_speed() or 0) / math.max(1e-9, a.get_researching_speed() or 0)
    elseif s.pumping then speed = speed * (b.get_pumping_speed() or 0) / math.max(1e-9, a.get_pumping_speed() or 0)
    else speed = speed * (b.get_crafting_speed() or 0) / math.max(1e-9, a.get_crafting_speed() or 0) end
    cons = cons * (b.energy_usage or 0) / math.max(1e-9, a.energy_usage or 0)
    local ea, eb = a.electric_energy_source_prototype, b.electric_energy_source_prototype
    if ea and eb and (ea.drain or 0) > 0 then c.drain = (s.drain or 0) * (eb.drain or 0) / ea.drain end
    c.machine = machine
  end
  c.speed = (s.speed or 0) * speed
  if s.lab then
    local ok, bonus = pcall(function() return force.laboratory_speed_bonus end)
    if ok and bonus then c.speed = c.speed * (1 + bonus) end
  end
  for _, k in ipairs({ "power", "fuel_power", "heat_power" }) do if s[k] then c[k] = s[k] * cons end end
  for p, v in pairs(s.pollution_per_tick or {}) do c.pollution_per_tick[p] = v * cons * poll end
  for p, v in pairs(s.pollution_per_joule or {}) do c.pollution_per_joule[p] = v * poll end
  local research = 0
  if s.mining then
    if b.uses_force_mining_productivity_bonus ~= false then research = force.mining_drill_productivity_bonus or 0 end
    c.productivity = math.max(0, new.productivity) + research
  elseif s.pumping then
    c.productivity = 0
  elseif s.lab then
    -- Lab productivity (research) is applied to the research progress by the factory, not to products.
    c.productivity = 0
  else
    -- A TURD recipe replacement: machines that ran the old recipe run the new one (only assembling machines,
    -- as in Pyanodons, and only when the machine can make it).
    local to = PT.recipe(force, s.recipe)
    local rp = prototypes.recipe[to]
    if to ~= s.recipe and rp and b.type == "assembling-machine" then
      for _, category in ipairs(rp.categories or {}) do
        if b.crafting_categories and b.crafting_categories[category] then c.recipe = to break end
      end
    end
    local rec = force.recipes[c.recipe]
    research = rec and rec.productivity_bonus or 0
    local r = prototypes.recipe[c.recipe]
    c.productivity = math.min(math.max(0, new.productivity) + research, r and r.maximum_productivity or math.huge)
    local q = math.max(0, new.quality)
    c.quality_effect = q > 0 and q or nil
  end
  return c
end

function C.build(plan, dt, buffer_intervals, surcharge_pct, force)
  if type(plan) ~= "table" or plan.version ~= C.PLAN_VERSION or type(plan.steps) ~= "table" then
    return nil, "unknown plan format"
  end
  local psteps = {}
  for i, s in ipairs(plan.steps) do psteps[i] = C.effective(s, force) end
  local unlocked = force and force.valid and function(name) return force.is_quality_unlocked(name) end or nil
  local surcharge = 1 + (surcharge_pct or 0) / 100
  local steps, consumed, produced, flow, biggest = {}, {}, {}, {}, {}
  local ranges, temps, temp_flow = {}, {}, {}
  local heat_min
  local drain = (plan.beacon_power or 0) * surcharge
  local pollution = {}
  local total_power = 0
  -- Temperature ranges every consumer of each fluid accepts. Needed before products are keyed, so that a
  -- fluid made at a temperature its consumers reject (Py steam coolers, brick heaters) leaves through its
  -- own output port instead of feeding them.
  local accept = {}
  for _, s in ipairs(psteps) do
    local r = C.step_recipe(s)
    for _, ing in pairs(r and r.ingredients or {}) do
      if ing.type == "fluid" then
        local k = C.fkey(ing.name)
        local rg = accept[k] or { min = -math.huge, max = math.huge }
        rg.min = math.max(rg.min, ing.minimum_temperature or -math.huge)
        rg.max = math.min(rg.max, ing.maximum_temperature or math.huge)
        accept[k] = rg
      end
    end
    if s.fuel_fluid and s.fuel_min_temp then
      local k = C.fkey(s.fuel_fluid)
      local rg = accept[k] or { min = -math.huge, max = math.huge }
      rg.min = math.max(rg.min, s.fuel_min_temp)
      accept[k] = rg
    end
  end
  for i, s in ipairs(psteps) do
    local r = C.step_recipe(s)
    if not r then return nil, "recipe " .. tostring(s.recipe) .. " no longer exists" end
    local bad = check_recipe(r)
    if bad then return nil, "recipe " .. s.recipe .. " " .. bad end
    local rate = s.speed / (r.energy * 60)
    if rate <= 0 then return nil, "recipe " .. s.recipe .. " has no crafting speed" end
    local power = s.power * surcharge
    local st = { rate = rate, energy_per_craft = power / rate, ingredients = {}, products = {}, recipe = s.recipe,
                lab = s.lab, lab_prod = s.lab_prod }
    if (s.count or 0) > 0 and s.machine then
      -- Lines of identical machines share them (engine.lua E.rebalance): same machine, speed, power and fuel per machine.
      st.count = s.count
      st.gkey = string.format("%s|%.6f|%.6f|%s|%s", s.machine, s.speed / s.count, s.power / s.count, tostring(s.fuel), tostring(s.fuel_fluid))
    end
    local rq = s.quality or "normal"
    if not prototypes.quality[rq] then return nil, "quality " .. rq .. " no longer exists" end
    local spread = C.quality_spread(rq, s.quality_effect or 0, unlocked)
    for _, ing in pairs(r.ingredients) do
      local k = (ing.type == "fluid") and C.fkey(ing.name) or C.key(ing.name, rq)
      if ing.type == "fluid" then
        local rg = ranges[k] or { min = -math.huge, max = math.huge }
        rg.min = math.max(rg.min, ing.minimum_temperature or -math.huge)
        rg.max = math.min(rg.max, ing.maximum_temperature or math.huge)
        if rg.min > rg.max then return nil, "recipes need " .. ing.name .. " at incompatible temperatures" end
        ranges[k] = rg
      end
      st.ingredients[#st.ingredients + 1] = { key = k, amount = ing.amount }
      consumed[k] = true
      flow[k] = (flow[k] or 0) + rate * dt * ing.amount
      biggest[k] = math.max(biggest[k] or 0, ing.amount)
    end
    for _, p in pairs(r.products) do
      local fluid = p.type == "fluid"
      local k = fluid and C.fkey(p.name) or C.key(p.name, rq)
      local temp
      if fluid then
        local fp = prototypes.fluid[p.name]
        temp = p.temperature or (fp and fp.default_temperature) or 15
        local rg = accept[k]
        if rg and (temp < rg.min - 1e-6 or temp > rg.max + 1e-6) then k = C.fkey(p.name .. "#" .. string.format("%g", temp)) end
      end
      local base = p.amount or ((p.amount_min or 0) + (p.amount_max or 0)) / 2
      local top = p.amount or p.amount_max or 0
      -- Shared probability: one roll per craft picks among outputs (Py uranium separation gives one isotope
      -- or the other). Each output's own long-run amount is still its share of the roll, and the factory
      -- only promises long-run totals, so the expected value per product stays exact over time.
      local sp = p.shared_probability
      local share = sp and math.max(0, (sp.max or 1) - (sp.min or 0)) or 1
      local prob = (p.independent_probability or p.probability or 1) * share
      local ignored = p.ignored_by_productivity or 0
      local extra = p.extra_count_fraction or 0
      local expected = prob * (base + extra + math.max(0, base - ignored) * s.productivity)
      local maxv = (top + (extra > 0 and 1 or 0)) * (1 + s.productivity)
      if not fluid then maxv = math.ceil(maxv) end
      if fluid then
        st.products[#st.products + 1] = { key = k, expected = expected, max = maxv, fluid = true }
        -- Several producers of one fluid mix like in a pipe: flow-weighted temperature.
        local w = rate * expected
        temps[k] = ((temps[k] or 0) * (temp_flow[k] or 0) + temp * w) / math.max(1e-12, (temp_flow[k] or 0) + w)
        temp_flow[k] = (temp_flow[k] or 0) + w
        biggest[k] = math.max(biggest[k] or 0, maxv)
        produced[k] = true
        flow[k] = (flow[k] or 0) + rate * dt * expected
      else
        -- Items split by quality (fluids have none). A whole craft can land on one quality, so each
        -- quality's buffer must hold the whole batch.
        local qs = (p.affected_by_quality == false) and { [rq] = 1 } or spread
        local names = {}
        for qn in pairs(qs) do names[#names + 1] = qn end
        table.sort(names)
        for _, qn in ipairs(names) do
          local share_q = qs[qn]
          if share_q > 1e-12 then
            local kq = C.key(p.name, qn)
            st.products[#st.products + 1] = { key = kq, expected = expected * share_q, max = maxv }
            biggest[kq] = math.max(biggest[kq] or 0, maxv)
            produced[kq] = true
            flow[kq] = (flow[kq] or 0) + rate * dt * expected * share_q
          end
        end
      end
    end
    if s.fuel then
      -- Fuel is one more ingredient, in fractional units per craft; its burnt result (Py ash) is a product.
      local fp = prototypes.item[s.fuel]
      if not (fp and (fp.fuel_value or 0) > 0) then return nil, "fuel " .. tostring(s.fuel) .. " can no longer be burned" end
      local per_craft = s.fuel_power * surcharge / rate / fp.fuel_value
      local k = C.key(s.fuel, "normal")
      st.ingredients[#st.ingredients + 1] = { key = k, amount = per_craft }
      consumed[k] = true
      flow[k] = (flow[k] or 0) + rate * dt * per_craft
      biggest[k] = math.max(biggest[k] or 0, math.ceil(per_craft))
      if fp.burnt_result then
        local bk = C.key(fp.burnt_result.name, "normal")
        st.products[#st.products + 1] = { key = bk, expected = per_craft, max = math.ceil(per_craft) + 1 }
        biggest[bk] = math.max(biggest[bk] or 0, math.ceil(per_craft) + 1)
        produced[bk] = true
        flow[bk] = (flow[bk] or 0) + rate * dt * per_craft
      end
      st.pollution_per_craft = {}
      for pollutant, v in pairs(s.pollution_per_tick or {}) do st.pollution_per_craft[pollutant] = v / rate end
    elseif s.fuel_fluid then
      -- Fluid fuel: a fluid ingredient in exact amounts. Heat-only fluids must arrive at least as hot as
      -- when compressed, since their energy depends on temperature.
      if not prototypes.fluid[s.fuel_fluid] then return nil, "fuel fluid " .. s.fuel_fluid .. " no longer exists" end
      local per_craft = s.fuel_power * surcharge / rate / s.fuel_unit
      local k = C.fkey(s.fuel_fluid)
      st.ingredients[#st.ingredients + 1] = { key = k, amount = per_craft }
      consumed[k] = true
      flow[k] = (flow[k] or 0) + rate * dt * per_craft
      biggest[k] = math.max(biggest[k] or 0, per_craft)
      if s.fuel_min_temp then
        local rg = ranges[k] or { min = -math.huge, max = math.huge }
        rg.min = math.max(rg.min, s.fuel_min_temp)
        if rg.min > rg.max then return nil, "needs " .. s.fuel_fluid .. " at incompatible temperatures" end
        ranges[k] = rg
      end
      st.pollution_per_craft = {}
      for pollutant, v in pairs(s.pollution_per_tick or {}) do st.pollution_per_craft[pollutant] = v / rate end
    elseif s.heat_power then
      -- Heat: joules per craft, taken from the heat port above the hottest minimum working temperature.
      local per_craft = s.heat_power * surcharge / rate
      st.ingredients[#st.ingredients + 1] = { key = C.HEAT, amount = per_craft }
      consumed[C.HEAT] = true
      heat_min = math.max(heat_min or -math.huge, s.heat_min)
      st.pollution_per_craft = {}
      for pollutant, v in pairs(s.pollution_per_tick or {}) do st.pollution_per_craft[pollutant] = v / rate end
    end
    table.sort(st.ingredients, function(a, b) return a.key < b.key end)
    table.sort(st.products, function(a, b) return a.key < b.key end)
    steps[i] = st
    drain = drain + (s.drain or 0) * surcharge
    total_power = total_power + power
    for pollutant, v in pairs(s.pollution_per_joule or {}) do
      pollution[pollutant] = (pollution[pollutant] or 0) + v * power
    end
  end
  for pollutant, v in pairs(pollution) do pollution[pollutant] = v / math.max(1e-12, total_power) end

  -- Power equipment: generator steps run before the consumers (engine.lua); solar and accumulators are
  -- described for the factory, which supplies the free energy each update.
  local recipe_levels = engine.levels(steps)
  local gmap, groups = {}, {}
  for i, st in ipairs(steps) do
    if st.gkey then gmap[st.gkey] = gmap[st.gkey] or {}; table.insert(gmap[st.gkey], i) end
  end
  for _, g in pairs(gmap) do if #g > 1 then groups[#groups + 1] = g end end
  table.sort(groups, function(a, b) return a[1] < b[1] end)
  local power
  if plan.power and #plan.power > 0 then
    local ctx = { consumed = consumed, produced = produced, flow = flow, biggest = biggest, temps = temps,
                  temp_flow = temp_flow, ranges = ranges, dt = dt, C = C }
    local pc, perr = P.compile(plan.power, ctx)
    if not pc then return nil, perr end
    local offset = #steps
    for _, st in ipairs(pc.steps) do
      table.sort(st.ingredients, function(a, b) return a.key < b.key end)
      table.sort(st.products, function(a, b) return a.key < b.key end)
      steps[#steps + 1] = st
    end
    if pc.heat_min then heat_min = math.max(heat_min or -math.huge, pc.heat_min) end
    local levels = engine.levels(pc.steps)
    for _, level in ipairs(levels) do for j, idx in ipairs(level) do level[j] = idx + offset end end
    local slack = math.max(1, 2 * (pc.chain + pc.full_free))
    power = { levels = levels, chain = pc.chain, slack = slack, reserve_cap = pc.capacity + slack, capacity = pc.capacity,
              charge_per_tick = pc.rate, discharge_per_tick = pc.rate, free = pc.free,
              -- J per tick the factory can hand the grid at most from generators and accumulators (free sources add
              -- what they deliver).
              export_per_tick = pc.chain + pc.rate }
    for _, st in ipairs(pc.steps) do
      for pollutant, v in pairs(st.pollution_per_craft or {}) do if v == 0 then st.pollution_per_craft[pollutant] = nil end end
    end
  end

  local internal, cap = {}, {}
  for k in pairs(produced) do
    if consumed[k] then internal[k] = true end
    local name = C.split(k)
    local stack = C.is_fluid(k) and 1000 or (prototypes.item[name] and prototypes.item[name].stack_size or 50)
    local rg = ranges[k]
    if internal[k] and rg and (temps[k] < rg.min - 1e-6 or temps[k] > rg.max + 1e-6) then
      return nil, string.format("%s is made at %.0f degrees but a recipe needs %s to %s", name, temps[k], tostring(rg.min), tostring(rg.max))
    end
    -- At least two whole crafts must fit, or a recipe whose batch exceeds a stack would block forever
    -- (found with Pyanodons numal-mk02: 15 barrels per craft).
    cap[k] = math.max(stack, 2 * (biggest[k] or 0), math.ceil((flow[k] or 0) * buffer_intervals))
  end
  -- Items made inside and also used inside, but made faster than used (coal mined by burner drills that burn part of
  -- it): what the internal buffer cannot hold goes to the output port instead of stopping the producer.
  local net, spill = {}, {}
  for _, st in ipairs(steps) do
    for _, p in ipairs(st.products) do net[p.key] = (net[p.key] or 0) + st.rate * p.expected end
    for _, ing in ipairs(st.ingredients) do net[ing.key] = (net[ing.key] or 0) - st.rate * ing.amount end
  end
  for k in pairs(internal) do
    if not C.is_fluid(k) and k ~= C.HEAT and (net[k] or 0) > 1e-12 then spill[k] = true end
  end
  -- Every consumed fluid gets an input port (internal ones too, like items); outputs only for external products.
  local fluids_in, fluids_out = {}, {}
  for k in pairs(consumed) do if C.is_fluid(k) then fluids_in[#fluids_in + 1] = k end end
  for k in pairs(produced) do if C.is_fluid(k) and not consumed[k] then fluids_out[#fluids_out + 1] = k end end
  table.sort(fluids_in); table.sort(fluids_out)
  if #fluids_in > C.MAX_FLUID_PORTS or #fluids_out > C.MAX_FLUID_PORTS then
    return nil, string.format("needs %d input and %d output fluids; at most %d each fit on a factory", #fluids_in, #fluids_out, C.MAX_FLUID_PORTS)
  end
  local compiled = {
    steps = steps,
    levels = recipe_levels,
    groups = #groups > 0 and groups or nil,
    power = power,
    drain = drain,
    internal = internal,
    spill = spill,
    cap = cap,
    inputs = consumed,
    max_power = total_power + drain,
    pollution_per_joule = pollution,
    fluids_in = fluids_in,
    fluids_out = fluids_out,
    fluid_ranges = ranges,
    fluid_temperature = temps,
    heat_min = heat_min,
    dt = dt,
  }
  return compiled, nil
end

return C
