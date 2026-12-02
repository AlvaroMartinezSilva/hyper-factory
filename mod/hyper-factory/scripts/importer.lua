-- Factory Planner import: turn the player's open Factory Planner factory into a Hyper Factory plan.
--
-- Factory Planner's export lists, per line, the recipe, the machine and how many of it, modules, fuel and
-- beacons, but not the exact speed, productivity or energy (Py TURD hidden beacons, research bonuses and
-- beacon profiles are not in it). So each line is built once on a hidden surface, exactly as configured, and
-- compiled from the live machine like a compressed one (ADR-006); then it is scaled to the planned machine
-- count, rounded up. Furnaces pick their recipe by smelting, so a job can take a few ticks.
--
-- The result is like a blueprint: a plan and the list of machines, modules and beacons it needs. Nothing on
-- the hidden surface is kept, and items used there to start furnaces never reach the factory.

local C = require("scripts.compiler")
local P = require("scripts.power")

local I = {}
local SURFACE = "hyper-factory-scratch"
local SPACING = 48
local TIMEOUT = 600

local function surface(force)
  local s = game.surfaces[SURFACE]
  if not s then
    local ok, made = pcall(game.create_surface, SURFACE, {
      default_enable_all_autoplace_controls = false,
      autoplace_settings = { entity = { treat_missing_as_default = false, settings = {} },
                             decorative = { treat_missing_as_default = false, settings = {} } },
      no_enemies_mode = true,
    })
    s = ok and made or game.create_surface(SURFACE)
    s.generate_with_lab_tiles = true
    s.always_day = true
    s.peaceful_mode = true
  end
  pcall(function() force.set_surface_hidden(s, true) end)
  return s
end

local function qname(q)
  if q == nil then return "normal" end
  if type(q) == "string" then return q end
  return q.name or "normal"
end

-- Lines of a packed Factory Planner floor and its subfloors, in order.
local function collect(floor, out)
  for _, l in ipairs(floor and floor.lines or {}) do
    if l.class == "Floor" then collect(l, out)
    elseif l.class == "Line" and l.active ~= false and l.machine and l.recipe then out[#out + 1] = l end
  end
end

local function modules_of(set)
  local list = {}
  for _, m in ipairs(set and set.modules or {}) do
    list[#list + 1] = { name = m.proto.name, quality = qname(m.quality_proto), count = m.amount or 1 }
  end
  return list
end

-- Read a Factory Planner line into a plain spec. Returns spec or nil, error.
local function spec_of(l)
  local m = l.machine
  local s = {
    recipe = l.recipe.proto.name,
    machine = m.proto.name,
    quality = qname(m.quality_proto),
    amount = m.amount or 0,
    modules = modules_of(m.module_set),
  }
  if not prototypes.entity[s.machine] then return nil, "machine " .. s.machine .. " does not exist" end
  -- Factory Planner's mining lines are pseudo recipes named "impostor-<resource>".
  local res = s.recipe:match("^impostor%-(.+)$")
  local rp = res and prototypes.entity[res]
  local pumped = s.recipe:match("^impostor%-(.+)%-pumped$") or s.recipe:match("^impostor%-(.+)%-tile$")
  if s.recipe:find("^impostor%-research%-") then
    -- A research line: the packs of one unit and the unit time, as Factory Planner computed them.
    if prototypes.entity[s.machine].type ~= "lab" then return nil, s.machine .. " is not a lab" end
    local ings = {}
    for _, ing in ipairs(l.recipe.proto.ingredients or {}) do
      if ing.type == "item" then ings[#ings + 1] = { name = ing.name, amount = ing.amount } end
    end
    s.lab = { ingredients = ings, time = l.recipe.proto.energy }
    if not C.lab_recipe(s.lab) then return nil, "research line " .. s.recipe .. " has no packs or time" end
  elseif pumped and prototypes.fluid[pumped] then
    -- Offshore pumps ("impostor-<fluid>-pumped" for fixed fluids, "-tile" for fluid tiles): no ingredients.
    if prototypes.entity[s.machine].type ~= "offshore-pump" then return nil, s.machine .. " is not an offshore pump" end
    s.fluid = pumped
  elseif rp and rp.type == "resource" then
    if prototypes.entity[s.machine].type ~= "mining-drill" then return nil, s.machine .. " is not a mining drill" end
    s.resource = res
  elseif not prototypes.recipe[s.recipe] then
    return nil, "recipe " .. s.recipe .. " does not exist"
  end
  if m.fuel and m.fuel.proto then s.fuel = { name = m.fuel.proto.name, temperature = m.fuel.temperature } end
  local b = l.beacon
  if b and b.proto and b.proto.name ~= "" and (b.amount or 0) > 0 then
    s.beacon = { name = b.proto.name, quality = qname(b.quality_proto), amount = b.amount,
                 per_machine = b.amount_per_machine, modules = modules_of(b.module_set) }
  end
  return s
end

local function place_item(proto)
  local items = proto.items_to_place_this
  return items and items[1] and items[1].name, items and items[1] and (items[1].count or 1)
end

local function add_need(needs, index, name, quality, count)
  if not name or count <= 0 then return end
  local k = name .. "/" .. quality
  if index[k] then needs[index[k]].count = needs[index[k]].count + count
  else needs[#needs + 1] = { name = name, quality = quality, count = count }; index[k] = #needs end
end

-- Fill a furnace with two crafts of its recipe; fluids first (Py barrel machines need it).
local function fill_furnace(e, recipe)
  local r = prototypes.recipe[recipe]
  for _, ing in pairs(r.ingredients) do
    if ing.type == "fluid" then
      local fp = prototypes.fluid[ing.name]
      local t = math.max(fp.default_temperature, ing.minimum_temperature or -math.huge)
      if ing.maximum_temperature then t = math.min(t, ing.maximum_temperature) end
      pcall(e.insert_fluid, { name = ing.name, amount = ing.amount * 2, temperature = t })
    end
  end
  for _, ing in pairs(r.ingredients) do
    if ing.type == "item" then
      pcall(function() e.get_inventory(defines.inventory.crafter_input).insert({ name = ing.name, count = math.max(1, math.ceil(ing.amount)) * 2 }) end)
    end
  end
end

local function build_line(s, spec, x, y, force)
  local proto = prototypes.entity[spec.machine]
  if spec.lab then
    -- A lab needs no machine in the world either: speed, productivity and consumption come from its modules.
    if spec.beacon then return nil, "labs with beacons are not supported yet" end
    local fx = { speed = 0, productivity = 0, consumption = 0, pollution = 0 }
    for _, m in ipairs(spec.modules) do
      local ip = prototypes.item[m.name]
      for k in pairs(fx) do fx[k] = fx[k] + ((ip and ip.module_effects and ip.module_effects[k]) or 0) * m.count end
    end
    local fuel = spec.fuel and spec.fuel.name or C.default_fuel(proto)
    local step, err = C.lab_step(proto, spec.quality, spec.lab, fuel, { speed = fx.speed, productivity = fx.productivity,
      consumption = fx.consumption, pollution_bonus = fx.pollution })
    if not step then return nil, err end
    return { spec = spec, beacons = {}, field = {}, step = step, fx = fx }, nil
  end
  if spec.fluid then
    -- A pump needs no machine in the world: it is compiled from its prototype (no modules, no beacons).
    local fuel = spec.fuel and spec.fuel.name or C.default_fuel(proto)
    local step, err = C.pump_step(proto, spec.quality, spec.fluid, fuel, {})
    if not step then return nil, err end
    return { spec = spec, beacons = {}, field = {}, step = step }, nil
  end
  local field = {}
  if spec.resource then
    -- A patch of the resource under the whole mining area, so the drill has a mining target like a real one.
    local rp = prototypes.entity[spec.resource]
    local amount = rp.infinite_resource and (rp.normal_resource_amount or 1e6) or 1e6
    local r = math.ceil((proto.mining_drill_radius or 1) + 1)
    for dx = -r, r do
      for dy = -r, r do
        local ore = s.create_entity({ name = spec.resource, position = { x + dx, y + dy }, amount = amount })
        if ore then field[#field + 1] = ore end
      end
    end
    if #field == 0 then return nil, "could not place " .. spec.resource .. " to mine" end
  end
  local e = s.create_entity({ name = spec.machine, quality = spec.quality, position = { x, y }, force = force, raise_built = true })
  if not (e and e.valid) then
    for _, o in ipairs(field) do if o.valid then o.destroy() end end
    return nil, "could not build " .. spec.machine
  end
  local built = { machine = e, beacons = {}, spec = spec, field = field }
  if spec.resource then
    -- The drill finds its mining target on a later tick (checked in I.on_tick).
  elseif e.type == "assembling-machine" then
    local ok = pcall(function() e.set_recipe(spec.recipe) end)
    if not ok or not e.get_recipe() then return built, spec.machine .. " does not take recipe " .. spec.recipe end
  elseif e.type ~= "furnace" then
    return built, spec.machine .. " is not an assembling machine or furnace"
  end
  local inv = e.get_module_inventory()
  for _, m in ipairs(spec.modules) do
    local n = inv and inv.insert({ name = m.name, quality = m.quality, count = m.count }) or 0
    if n < m.count then return built, spec.machine .. " does not take " .. m.count .. "x " .. m.name end
  end
  if spec.fuel then
    if prototypes.item[spec.fuel.name] and e.burner and e.burner.inventory then
      e.burner.inventory.insert({ name = spec.fuel.name, count = 1 })
    elseif prototypes.fluid[spec.fuel.name] then
      local fp = prototypes.fluid[spec.fuel.name]
      pcall(e.insert_fluid, { name = spec.fuel.name, amount = 100, temperature = spec.fuel.temperature or fp.default_temperature })
    end
  end
  if spec.beacon then
    -- All beacons on one spot next to the machine: script placement ignores collisions, and only how many
    -- reach the machine matters for its effects (beacon profile).
    local bp = prototypes.entity[spec.beacon.name]
    if not bp then return built, "beacon " .. spec.beacon.name .. " does not exist" end
    local box, bbox = proto.collision_box, bp.collision_box
    local bx = x + box.right_bottom.x + (bbox.right_bottom.x - bbox.left_top.x) / 2 + 0.1
    for _ = 1, math.ceil(spec.beacon.amount - 1e-6) do
      local b = s.create_entity({ name = spec.beacon.name, quality = spec.beacon.quality, position = { bx, y }, force = force, raise_built = true })
      if not b then return built, "could not build beacon " .. spec.beacon.name end
      built.beacons[#built.beacons + 1] = b
      local binv = b.get_inventory(defines.inventory.beacon_modules)
      for _, m in ipairs(spec.beacon.modules) do
        local n = binv and binv.insert({ name = m.name, quality = m.quality, count = m.count }) or 0
        if n < m.count then return built, spec.beacon.name .. " does not take " .. m.count .. "x " .. m.name end
      end
    end
  end
  if e.type == "furnace" then fill_furnace(e, spec.recipe) end
  return built, nil
end

local function cleanup(job)
  for _, b in ipairs(job.built or {}) do
    for _, x in ipairs(b.beacons or {}) do if x.valid then x.destroy() end end
    if b.machine and b.machine.valid then b.machine.destroy() end
    for _, o in ipairs(b.field or {}) do if o.valid then o.destroy() end end
  end
  for _, x in ipairs(job.helpers or {}) do if x.valid then x.destroy() end end
end

local function finish(job)
  local force = job.force
  local plan = { version = C.PLAN_VERSION, steps = {}, beacon_power = 0, escrow = {}, contents = {}, machine_count = 0, beacon_count = 0 }
  local needs, index, errors, skipped = {}, {}, {}, {}
  for i, b in ipairs(job.built) do
    local spec = b.spec
    local n = math.ceil(spec.amount - 1e-6)
    -- Factory Planner leaves some lines at 0 machines (nothing needed, or unsolved): say so, never guess.
    if n < 1 then skipped[#skipped + 1] = spec.recipe end
    if n >= 1 then
      local ents = { b.machine }
      for _, x in ipairs(b.beacons) do ents[#ents + 1] = x end
      local part, errs
      if b.step then
        local st = b.step
        local fx = b.fx or {}
        st.machine, st.fx, st.turd = spec.machine, { speed = fx.speed or 0, productivity = 0, consumption = fx.consumption or 0,
          pollution = fx.pollution or 0, quality = 0 }, {}
        part = { steps = { st }, beacon_power = 0 }
      else
        part, errs = C.compile_entities(ents, force)
      end
      if not part then
        errors[#errors + 1] = string.format("line %d (%s): %s", i, spec.recipe, errs and errs[1] or "?")
      else
        for _, st in ipairs(part.steps) do
          C.scale_step(st, n)
          st.progress = 0
          plan.steps[#plan.steps + 1] = st
        end
        local item, per = place_item(prototypes.entity[spec.machine])
        add_need(needs, index, item, spec.quality, n * (per or 1))
        for _, m in ipairs(spec.modules) do add_need(needs, index, m.name, m.quality, n * m.count) end
        plan.machine_count = plan.machine_count + n
        if spec.beacon and #b.beacons > 0 then
          -- Shared beacons: Factory Planner's beacons per machine ratio; otherwise every machine has its own.
          local total = spec.beacon.per_machine and math.ceil(spec.beacon.per_machine * spec.amount - 1e-6) or spec.beacon.amount * n
          plan.beacon_power = plan.beacon_power + part.beacon_power / #b.beacons * total
          plan.beacon_count = plan.beacon_count + total
          local bitem, bper = place_item(prototypes.entity[spec.beacon.name])
          add_need(needs, index, bitem, spec.beacon.quality, total * (bper or 1))
          for _, m in ipairs(spec.beacon.modules) do add_need(needs, index, m.name, m.quality, total * m.count) end
          -- The line's own beacons, so the line can be resized later (C.resize_line).
          if #part.steps == 1 then
            local st = plan.steps[#plan.steps]
            st.beacon_items = { { name = bitem, quality = spec.beacon.quality, count = total * (bper or 1), beacon = true } }
            for _, m in ipairs(spec.beacon.modules) do
              st.beacon_items[#st.beacon_items + 1] = { name = m.name, quality = m.quality, count = total * m.count }
            end
            st.beacon_power = part.beacon_power / #b.beacons * total
          end
        end
      end
    end
  end
  cleanup(job)
  -- Blueprints of the factory list plan.escrow as what it needs.
  for _, c in ipairs(needs) do plan.escrow[#plan.escrow + 1] = { name = c.name, quality = c.quality, count = c.count } end
  -- Boilers and generators of the Factory Planner factory: power equipment, checked as a whole by the build below.
  for _, pw in ipairs(job.powers or {}) do
    local _, perr = P.check(pw)
    if perr then errors[#errors + 1] = pw.name .. ": " .. perr
    else
      plan.power = plan.power or {}
      plan.power[#plan.power + 1] = pw
      plan.power_count = (plan.power_count or 0) + pw.count
      local item, per = P.place_item(pw.name)
      add_need(needs, index, item, pw.quality, pw.count * (per or 1))
    end
  end
  for _, c in ipairs(needs) do
    local found
    for _, e in ipairs(plan.escrow) do if e.name == c.name and e.quality == c.quality then e.count = c.count found = true end end
    if not found then plan.escrow[#plan.escrow + 1] = { name = c.name, quality = c.quality, count = c.count } end
  end
  if #errors == 0 and #plan.steps == 0 then errors[1] = "the Factory Planner factory has no lines with machines" end
  if #errors > 0 then return nil, errors end
  local _, err = C.build(plan, 60, 4, 0, force)
  if err then return nil, { err } end
  return { plan = plan, needs = needs, skipped = skipped, unsupported = job.unsupported }, nil
end

--- Start importing the player's open Factory Planner factory. Returns a job id or nil, error.
function I.start(player)
  if not (script.active_mods["factoryplanner"] and remote.interfaces["fp-interface"]) then
    return nil, "Factory Planner is not installed"
  end
  local ok, packed = pcall(remote.call, "fp-interface", "export_current_factory", player.index)
  if not ok then return nil, "Factory Planner export failed: " .. tostring(packed) end
  if not packed then return nil, "open a factory in Factory Planner first" end
  local lines = {}
  collect(packed.top_floor, lines)
  if #lines == 0 then return nil, "the Factory Planner factory has no lines" end
  local specs, unsupported, powers = {}, {}, {}
  for i, l in ipairs(lines) do
    local rname = l.recipe.proto.name
    local res = rname:match("^impostor%-(.+)$")
    local mining = res and prototypes.entity[res] and prototypes.entity[res].type == "resource"
    local pumping = (rname:match("^impostor%-(.+)%-pumped$") or rname:match("^impostor%-(.+)%-tile$")) ~= nil
    local researching = rname:find("^impostor%-research%-") ~= nil
    local m = l.machine
    local mproto = m and prototypes.entity[m.proto.name]
    local plant = mproto and P.TYPES[mproto.type] and mproto.type ~= "electric-energy-interface"
    if rname:find("^impostor%-") and plant and (m.amount or 0) > 0 then
      -- Factory Planner's boiler ("impostor-boil-...") and electricity lines are power equipment: they go to
      -- the plan's power list, which the factory simulates from the prototypes (ADR-002).
      local pw = { name = mproto.name, quality = qname(m.quality_proto), count = math.ceil(m.amount - 1e-6) }
      if m.fuel and m.fuel.proto then
        if prototypes.item[m.fuel.proto.name] then pw.fuel = m.fuel.proto.name else pw.fuel_fluid = m.fuel.proto.name end
      end
      powers[#powers + 1] = pw
    elseif rname:find("^impostor%-") and not mining and not pumping and not researching then
      -- Factory Planner's pseudo recipes (mining, research, pumping...) have no prototype: skip them, say so.
      unsupported[#unsupported + 1] = (rname:gsub("^impostor%-", ""):sub(1, 40))
    else
      local spec, err = spec_of(l)
      if not spec then return nil, "line " .. i .. ": " .. err end
      specs[#specs + 1] = spec
    end
  end
  if #specs == 0 and #powers > 0 then return nil, "the Factory Planner factory has only power lines; add machines too" end
  if #specs == 0 then return nil, "the Factory Planner factory has no supported lines (only " .. table.concat(unsupported, ", ") .. ")" end
  local s = surface(player.force)
  storage.import_next = (storage.import_next or 0) + 1
  local id = storage.import_next
  -- Each job gets its own row of the hidden surface, so jobs never meet.
  local y = (id % 256) * 128
  local job = { powers = powers, unsupported = unsupported, id = id, player_index = player.index, force = player.force, name = packed.name, built = {}, helpers = {}, tick = game.tick }
  for i = 1, #specs do s.request_to_generate_chunks({ (i - 1) * SPACING, y }, 1) end
  s.force_generate_chunk_requests()
  for i, spec in ipairs(specs) do
    local x = (i - 1) * SPACING
    -- One pole and one power source per line: no wires to connect.
    for _, name in ipairs({ "hyper-factory-scratch-pole", "hyper-factory-scratch-power" }) do
      local h = s.create_entity({ name = name, position = { x + (name:find("power") and 4 or 0), y + 20 }, force = player.force })
      if h then
        if h.type == "electric-energy-interface" then h.energy = 1e11 end
        job.helpers[#job.helpers + 1] = h
      end
    end
    local built, err = build_line(s, spec, x, y, player.force)
    if built then job.built[#job.built + 1] = built end
    if err then
      cleanup(job)
      return nil, "line " .. i .. " (" .. spec.recipe .. "): " .. err
    end
  end
  storage.imports = storage.imports or {}
  storage.imports[id] = job
  return id, nil
end

--- Advance import jobs. `done(job, tags, errors)` is called once per finished job.
function I.on_tick(tick, done)
  if not storage.imports or not next(storage.imports) then return end
  for id, job in pairs(storage.imports) do
    local ready, failed = true, nil
    for _, x in ipairs(job.helpers) do if x.valid and x.type == "electric-energy-interface" then x.energy = 1e11 end end
    for _, b in ipairs(job.built) do
      local e = b.machine
      if b.step then
        -- a pump compiled from its prototype: nothing to wait for
      elseif not (e and e.valid) then failed = "a machine on the import surface was removed" break
      else
      local hsrc = e.prototype.heat_energy_source_prototype
      if hsrc then e.temperature = hsrc.max_temperature or 1000 end
      if b.spec.resource then
        if not (e.mining_target and e.mining_target.valid) then ready = false end
      elseif e.type == "furnace" then
        local r = e.get_recipe()
        if r then
          if r.name ~= b.spec.recipe then failed = e.name .. " picked " .. r.name .. " instead of " .. b.spec.recipe break end
          -- Stop it before it finishes a craft: clear its inputs and outputs.
          for _, inv_id in ipairs({ defines.inventory.crafter_input, defines.inventory.crafter_output }) do
            local inv = e.get_inventory(inv_id)
            if inv then inv.clear() end
          end
        else
          ready = false
        end
      end
      end
    end
    if failed or (not ready and tick - job.tick > TIMEOUT) then
      cleanup(job)
      storage.imports[id] = nil
      done(job, nil, { failed or "a furnace did not start or a drill found nothing to mine; check ingredients and energy" })
    elseif ready then
      storage.imports[id] = nil
      local tags, errors = finish(job)
      done(job, tags, errors)
    end
  end
end

return I
