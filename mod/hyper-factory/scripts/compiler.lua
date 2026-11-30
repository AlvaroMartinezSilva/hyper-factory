-- Factory compiler: turns built machines into a serializable plan, and a plan into the engine's compiled form.
-- Fail closed (ADR-002): anything that cannot be simulated exactly is rejected with a readable reason.
-- Machine speed, productivity and consumption are read from the live entities, so modules and beacons
-- (including Pyanodons machines that only run with a module, see docs/PY_MODULE_CENSUS.md) are exact.

local engine = require("scripts.engine")

local C = {}
C.PLAN_VERSION = 1

function C.key(name, quality) return name .. "/" .. (quality or "normal") end
function C.split(key) return key:match("^(.*)/([^/]+)$") end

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
    if ing.type ~= "item" then return "uses fluid " .. ing.name .. " (fluids are not supported yet)" end
    if spoils(ing.name) then return "uses spoilable " .. ing.name .. " (spoilage is not supported yet)" end
  end
  for _, p in pairs(recipe.products) do
    if p.type ~= "item" then return "produces " .. (p.type or "?") .. " " .. p.name .. " (only items are supported yet)" end
    if spoils(p.name) then return "produces spoilable " .. p.name .. " (spoilage is not supported yet)" end
    local sp = p.shared_probability
    if sp and ((sp.min or 0) ~= 0 or (sp.max or 1) ~= 1) then return "has correlated outputs (shared probability)" end
  end
  return nil
end

local function module_has_quality(stack)
  local proto = prototypes.item[stack.name]
  local effects = proto and proto.module_effects
  return effects and (effects.quality or 0) > 0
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

  local selected, machines, beacons = {}, {}, {}
  for _, e in pairs(entities) do
    if e.valid and e.force == force then
      if e.type == "assembling-machine" or e.type == "furnace" then
        machines[#machines + 1] = e
        selected[e.unit_number] = true
      elseif e.type == "beacon" then
        beacons[#beacons + 1] = e
        selected[e.unit_number] = true
      end
    end
  end
  if #machines == 0 then return nil, { "no assembling machines or furnaces selected" } end
  table.sort(machines, function(a, b) return a.unit_number < b.unit_number end)
  table.sort(beacons, function(a, b) return a.unit_number < b.unit_number end)

  local steps, step_index = {}, {}
  local escrow, escrow_index = {}, {}
  local contents, contents_index = {}, {}
  local beacon_power = 0

  for _, e in ipairs(machines) do
    local proto = e.prototype
    local recipe, rq = e.get_recipe()
    local elec = proto.electric_energy_source_prototype
    local item, item_count = placing_item(e)
    if not elec then fail(e, "does not run on electricity (fuel and heat machines are not supported yet)")
    elseif not recipe then fail(e, "has no active recipe" .. (e.type == "furnace" and " (let it smelt once first)" or ""))
    elseif qname(rq) ~= "normal" then fail(e, "crafts a " .. qname(rq) .. " quality recipe (quality is not supported yet)")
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
      if modules then
        for _, c in pairs(modules.get_contents()) do
          if module_has_quality(c) then fail(e, "has quality modules (quality is not supported yet)") end
        end
      end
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
        local skey = recipe.name .. "|" .. string.format("%.6f", prod) .. "|" .. string.format("%.6f", cons)
        local s = steps[step_index[skey] or 0]
        if not s then
          s = { recipe = recipe.name, productivity = prod, consumption = cons, speed = 0, power = 0, drain = 0,
                progress = 0, machines = {}, count = 0, pollution_per_joule = {} }
          steps[#steps + 1] = s
          step_index[skey] = #steps
        end
        local usage = (proto.energy_usage or 0) * math.max(0.2, 1 + cons)
        local pmult = (rproto.emissions_multiplier or 1) * math.max(0.2, 1 + (e.pollution_bonus or 0))
        for pollutant, perj in pairs(elec.emissions_per_joule or {}) do
          -- weighted by this machine's share of the step's working power
          s.pollution_per_joule[pollutant] = ((s.pollution_per_joule[pollutant] or 0) * s.power + perj * pmult * usage) / math.max(1e-12, s.power + usage)
        end
        s.speed = s.speed + e.crafting_speed
        s.power = s.power + usage
        s.drain = s.drain + (elec.drain or 0)
        s.progress = s.progress + (e.crafting_progress or 0)
        s.count = s.count + 1
        s.machines[e.name] = (s.machines[e.name] or 0) + 1
        add_item(escrow, escrow_index, item, qname(e.quality), item_count)
        if modules then
          for _, c in pairs(modules.get_contents()) do add_item(escrow, escrow_index, c.name, c.quality, c.count) end
        end
        for _, inv_id in ipairs({ defines.inventory.crafter_input, defines.inventory.crafter_output }) do
          local inv = e.get_inventory(inv_id)
          if inv then
            for _, c in pairs(inv.get_contents()) do add_item(contents, contents_index, c.name, c.quality, c.count) end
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
          if module_has_quality(c) then fail(b, "has quality modules (quality is not supported yet)") end
          add_item(escrow, escrow_index, c.name, c.quality, c.count)
        end
      end
      beacon_power = beacon_power + (b.prototype.energy_usage or 0) + (elec.drain or 0)
    end
  end

  if #errors > 0 then return nil, errors end
  local plan = {
    version = C.PLAN_VERSION,
    steps = steps,
    beacon_power = beacon_power,
    escrow = escrow,
    contents = contents,
    machine_count = #machines,
    beacon_count = #beacons,
  }
  local _, err = C.build(plan, 60, 4, 0)
  if err then return nil, { err } end
  return plan, nil
end

--- Build the engine's compiled form from a plan with current prototypes and settings.
-- Returns compiled, nil or nil, error.
function C.build(plan, dt, buffer_intervals, surcharge_pct)
  if type(plan) ~= "table" or plan.version ~= C.PLAN_VERSION or type(plan.steps) ~= "table" then
    return nil, "unknown plan format"
  end
  local surcharge = 1 + (surcharge_pct or 0) / 100
  local steps, consumed, produced, flow, biggest = {}, {}, {}, {}, {}
  local drain = (plan.beacon_power or 0) * surcharge
  local pollution = {}
  local total_power = 0
  for i, s in ipairs(plan.steps) do
    local r = prototypes.recipe[s.recipe]
    if not r then return nil, "recipe " .. tostring(s.recipe) .. " no longer exists" end
    local bad = check_recipe(r)
    if bad then return nil, "recipe " .. s.recipe .. " " .. bad end
    local rate = s.speed / (r.energy * 60)
    if rate <= 0 then return nil, "recipe " .. s.recipe .. " has no crafting speed" end
    local power = s.power * surcharge
    local st = { rate = rate, energy_per_craft = power / rate, ingredients = {}, products = {}, recipe = s.recipe }
    for _, ing in pairs(r.ingredients) do
      local k = C.key(ing.name, "normal")
      st.ingredients[#st.ingredients + 1] = { key = k, amount = ing.amount }
      consumed[k] = true
      flow[k] = (flow[k] or 0) + rate * dt * ing.amount
      biggest[k] = math.max(biggest[k] or 0, ing.amount)
    end
    for _, p in pairs(r.products) do
      local k = C.key(p.name, "normal")
      local base = p.amount or ((p.amount_min or 0) + (p.amount_max or 0)) / 2
      local top = p.amount or p.amount_max or 0
      local prob = p.independent_probability or p.probability or 1
      local ignored = p.ignored_by_productivity or 0
      local extra = p.extra_count_fraction or 0
      local expected = prob * (base + extra + math.max(0, base - ignored) * s.productivity)
      local maxv = math.ceil((top + (extra > 0 and 1 or 0)) * (1 + s.productivity))
      st.products[#st.products + 1] = { key = k, expected = expected, max = maxv }
      biggest[k] = math.max(biggest[k] or 0, maxv)
      produced[k] = true
      flow[k] = (flow[k] or 0) + rate * dt * expected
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

  local internal, cap = {}, {}
  for k in pairs(produced) do
    if consumed[k] then internal[k] = true end
    local name = C.split(k)
    local stack = prototypes.item[name] and prototypes.item[name].stack_size or 50
    -- At least two whole crafts must fit, or a recipe whose batch exceeds a stack would block forever
    -- (found with Pyanodons numal-mk02: 15 barrels per craft).
    cap[k] = math.max(stack, 2 * (biggest[k] or 0), math.ceil((flow[k] or 0) * buffer_intervals))
  end
  local compiled = {
    steps = steps,
    levels = engine.levels(steps),
    drain = drain,
    internal = internal,
    cap = cap,
    inputs = consumed,
    max_power = total_power + drain,
    pollution_per_joule = pollution,
    dt = dt,
  }
  return compiled, nil
end

return C
