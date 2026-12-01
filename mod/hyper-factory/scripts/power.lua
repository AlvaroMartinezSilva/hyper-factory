-- Power equipment of a compressed factory: solar and wind panels, accumulators, boilers, heat exchangers,
-- steam and gas turbines, burner generators. Everything is derived from the entity prototypes, so modded
-- equipment works as long as it is one of these prototype types (Pyanodons wind turbines are solar panels
-- whose output follows a surface property). Anything else is rejected with a reason (ADR-002).
--
-- Model (docs/ENERGY_ENGINE.md):
--   * A generator step runs `count` entities; one craft is one tick of an entity at full power, so every
--     amount below is per tick. Ingredients and products are exact: a boiler burns fuel and water and makes steam,
--     a turbine burns steam, and both are limited by the same flows the native entities have.
--   * Free sources (solar, wind) produce energy without inputs. The factory computes their output each update
--     from the surface (light and surface properties); the engine uses it before anything else.
--   * Accumulators are an internal energy reserve with the native capacity and flow limit.

local P = {}

-- Electric energy interfaces are accepted only as fixed generators (KS Power's wind turbine: 15 kW, no script):
-- they make power, use none and take none from the grid. Other interfaces (this mod's own buildings, script-driven
-- ones) are not power equipment and are left out of a selection.
local TYPES = { ["solar-panel"] = true, ["accumulator"] = true, ["boiler"] = true, ["generator"] = true, ["burner-generator"] = true,
                ["electric-energy-interface"] = true }
P.TYPES = TYPES
P.TYPE_LIST = { "solar-panel", "accumulator", "boiler", "generator", "burner-generator", "electric-energy-interface" }

local function qn(q)
  if q == nil then return "normal" end
  if type(q) == "string" then return q end
  return q.name or "normal"
end

-- Prototype reads that raise for the wrong entity type return nil instead.
local function attr(proto, key)
  local ok, v = pcall(function() return proto[key] end)
  return ok and v or nil
end
local function call(proto, key, quality)
  local ok, v = pcall(function() return proto[key](quality) end)
  return ok and v or nil
end

--- J per tick a fixed-output electric energy interface makes, or nil, reason when it is not one.
function P.fixed_output(proto, quality)
  if proto.type ~= "electric-energy-interface" then return nil, proto.name .. " is not an electric energy interface" end
  -- Values from the data stage (data-final-fixes.lua): the runtime API has no interface energy_production.
  local md = prototypes.mod_data and prototypes.mod_data["hyper-factory-eei"]
  local v = md and md.data[proto.name]
  if not v then return nil, proto.name .. ": its output could not be read" end
  if not (v.production > 0) then return nil, proto.name .. " makes no power by itself" end
  if v.usage > 0 then return nil, proto.name .. " also uses power (not a plain generator)" end
  if v.input > 0 then return nil, proto.name .. " also takes power from the grid (not a plain generator)" end
  local made = v.production
  if v.output and v.output < made then made = v.output end
  return made
end

--- Whether a built entity is power equipment a factory can take (fixed-output interfaces only).
function P.wanted(e)
  if not TYPES[e.type] then return false end
  if e.type ~= "electric-energy-interface" then return true end
  return P.fixed_output(e.prototype, e.quality) ~= nil
end

--- The item that places an entity prototype, and how many of it. Nil when there is none.
function P.place_item(name)
  local proto = prototypes.entity[name]
  local items = proto and proto.items_to_place_this
  if items and items[1] then return items[1].name, items[1].count or 1 end
  return nil
end

local function fluid_box(proto, production_type)
  for _, fb in ipairs(attr(proto, "fluidbox_prototypes") or {}) do
    if fb.production_type == production_type or (production_type == "input" and fb.production_type == "input-output") then
      return fb
    end
  end
  return nil
end

--- Short text for lists and tooltips.
function P.label(spec)
  local s = spec.count .. "x [entity=" .. spec.name .. "]"
  if spec.fuel then s = s .. " [item=" .. spec.fuel .. "]" end
  if spec.fuel_fluid then s = s .. " [fluid=" .. spec.fuel_fluid .. "]" end
  return s
end

--- Check a spec and return its prototype, or nil and a reason. Cheap: no engine step is built.
function P.check(spec)
  if type(spec) ~= "table" or type(spec.name) ~= "string" then return nil, "no equipment given" end
  local proto = prototypes.entity[spec.name]
  if not proto then return nil, spec.name .. " does not exist" end
  if not TYPES[proto.type] then
    return nil, spec.name .. " is a " .. proto.type .. ", not power equipment the factory can simulate (supported: "
      .. table.concat(P.TYPE_LIST, ", ") .. ")"
  end
  if proto.type == "electric-energy-interface" then
    local ok, why = P.fixed_output(proto, spec.quality)
    if not ok then return nil, why end
  end
  if not P.place_item(spec.name) then return nil, spec.name .. " cannot be placed from an item, so it cannot be returned" end
  if not (type(spec.count) == "number" and spec.count >= 1) then return nil, "the count must be at least 1" end
  return proto, nil
end

-- Fuel an item burner needs: its name and energy per item.
local function item_fuel(spec, burner, who)
  if not spec.fuel then return nil, who .. " needs a fuel; choose the item it burns" end
  local item = prototypes.item[spec.fuel]
  if not item then return nil, "fuel " .. spec.fuel .. " does not exist" end
  if not ((item.fuel_value or 0) > 0) then return nil, spec.fuel .. " has no fuel value" end
  local cats = burner and burner.fuel_categories
  local own = item.fuel_categories
  if cats and own then
    local fits = false
    -- The burner lists its categories as a set, the item as an array.
    for _, category in pairs(own) do if cats[category] then fits = true break end end
    if not fits then return nil, who .. " cannot burn " .. spec.fuel end
  end
  return item, nil
end

--- Compile equipment into engine pieces.
-- list: array of { name, quality, count, fuel?, fuel_fluid? }; ctx: the compiler's tables
-- (consumed, produced, flow, biggest, temps, temp_flow, ranges, dt) which are updated in place.
-- Returns { steps = {...}, free = {...}, chain = J/tick, accumulators = {capacity, rate} , heat_min = number|nil }
-- or nil, error.
function P.compile(list, ctx)
  local out = { steps = {}, free = {}, chain = 0, capacity = 0, rate = 0, heat_min = nil, full_free = 0 }
  local dt = ctx.dt
  local C = ctx.C

  local function add_ing(st, key, amount)
    if amount <= 0 then return end
    st.ingredients[#st.ingredients + 1] = { key = key, amount = amount }
    ctx.consumed[key] = true
    ctx.flow[key] = (ctx.flow[key] or 0) + st.rate * dt * amount
    ctx.biggest[key] = math.max(ctx.biggest[key] or 0, amount)
  end
  local function add_prod(st, key, amount, fluid, temp)
    if amount <= 0 then return end
    local maxv = fluid and amount or (math.ceil(amount) + 1)
    st.products[#st.products + 1] = { key = key, expected = amount, max = maxv, fluid = fluid or nil }
    ctx.produced[key] = true
    ctx.flow[key] = (ctx.flow[key] or 0) + st.rate * dt * amount
    ctx.biggest[key] = math.max(ctx.biggest[key] or 0, maxv)
    if fluid and temp then
      local w = st.rate * amount
      ctx.temps[key] = ((ctx.temps[key] or 0) * (ctx.temp_flow[key] or 0) + temp * w) / math.max(1e-12, (ctx.temp_flow[key] or 0) + w)
      ctx.temp_flow[key] = (ctx.temp_flow[key] or 0) + w
    end
  end
  local function new_step(spec, joules)
    return { rate = spec.count, energy_per_craft = 0, ingredients = {}, products = {}, recipe = spec.name,
             generator = spec.name, joules = joules, pollution_per_craft = {} }
  end
  local function burnt(st, item, per_tick)
    if item.burnt_result then add_prod(st, C.key(item.burnt_result.name, "normal"), per_tick, false) end
  end

  -- Boilers and heat exchangers first: the steam they make decides what turbines get.
  local order = {}
  for i, spec in ipairs(list) do order[#order + 1] = { i = i, spec = spec, rank = (prototypes.entity[spec.name] and prototypes.entity[spec.name].type == "generator") and 2 or 1 } end
  table.sort(order, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.i < b.i end)

  for _, o in ipairs(order) do
    local spec = o.spec
    local proto, err = P.check(spec)
    if not proto then return nil, err end
    local q = qn(spec.quality)
    local who = spec.name
    local t = proto.type

    if t == "solar-panel" then
      local per_tick = call(proto, "get_max_energy_production", q)
      if not per_tick or per_tick <= 0 then return nil, who .. " has no output" end
      local prop = attr(proto, "solar_panel_solar_coefficient_property")
      local prop_name = prop and (prop.name or prop) or "solar-power"
      -- Measured: output = nominal x property value / the property's DEFAULT value. solar-power defaults to 100, but
      -- Py's py-wind-speed defaults to 1, so a fixed /100 would make Py wind 100 times too weak.
      local pp = prototypes.surface_property and prototypes.surface_property[prop_name]
      local default = pp and pp.default_value
      out.free[#out.free + 1] = {
        name = spec.name, per_tick = per_tick * spec.count, property = prop_name,
        default = (type(default) == "number" and default ~= 0) and default or 100,
        at_day = attr(proto, "solar_panel_performance_at_day") or 1, at_night = attr(proto, "solar_panel_performance_at_night") or 0,
      }
      out.full_free = out.full_free + per_tick * spec.count

    elseif t == "electric-energy-interface" then
      -- A fixed generator: the same output day and night, whatever the surface (like the native entity).
      local per_tick = P.fixed_output(proto, q)
      out.free[#out.free + 1] = { name = spec.name, per_tick = per_tick * spec.count, constant = true }
      out.full_free = out.full_free + per_tick * spec.count

    elseif t == "accumulator" then
      local es = attr(proto, "electric_energy_source_prototype")
      local cap = es and es.buffer_capacity
      local flow = call(proto, "get_max_energy_production", q) or call(proto, "get_max_energy_usage", q)
      if not (cap and cap > 0) then return nil, who .. " has no capacity" end
      if not (flow and flow > 0) then return nil, who .. " has no flow limit the factory can read" end
      out.capacity = out.capacity + cap * spec.count
      out.rate = out.rate + flow * spec.count

    elseif t == "boiler" then
      if attr(proto, "boiler_mode") ~= "output-to-separate-pipe" then return nil, who .. " heats its fluid inside the box (not supported)" end
      local fin, fout = fluid_box(proto, "input"), fluid_box(proto, "output")
      if not (fin and fin.filter and fout and fout.filter) then return nil, who .. " has no fixed input and output fluids" end
      local heat = call(proto, "get_max_energy_usage", q)
      local target = attr(proto, "target_temperature")
      if not (heat and heat > 0 and target) then return nil, who .. " has no heating power or target temperature" end
      local water = prototypes.fluid[fin.filter.name]
      -- Measured: a vanilla boiler makes 60 steam/s from 1.8 MW, which is 150 degrees times the heat capacity of the
      -- OUTPUT fluid (steam, 200 J/K); water's own 2000 J/K does not enter.
      local out_fluid = prototypes.fluid[fout.filter.name]
      local unit = (target - water.default_temperature) * ((out_fluid and out_fluid.heat_capacity) or 0)
      if unit <= 0 then return nil, who .. " heats nothing" end
      local steam_per_tick = heat / unit
      local st = new_step(spec, nil)
      local burner, fsrc, hsrc = attr(proto, "burner_prototype"), attr(proto, "fluid_energy_source_prototype"), attr(proto, "heat_energy_source_prototype")
      add_ing(st, C.fkey(water.name), steam_per_tick)
      if burner then
        local item, e = item_fuel(spec, burner, who)
        if not item then return nil, e end
        local per_tick = heat / math.max(1e-9, burner.effectivity or 1) / item.fuel_value
        add_ing(st, C.key(item.name, "normal"), per_tick)
        burnt(st, item, per_tick)
        for pollutant, perj in pairs(burner.emissions_per_joule or {}) do st.pollution_per_craft[pollutant] = perj * heat end
      elseif fsrc then
        if not fsrc.burns_fluid then return nil, who .. " runs on the heat of a fluid (not supported); use a burning fuel" end
        local name = spec.fuel_fluid
        local fp = name and prototypes.fluid[name]
        if not fp then return nil, who .. " needs a fuel fluid; choose the fluid it burns" end
        if not ((fp.fuel_value or 0) > 0) then return nil, name .. " has no fuel value" end
        add_ing(st, C.fkey(name), heat / math.max(1e-9, fsrc.effectivity or 1) / fp.fuel_value)
        for pollutant, perj in pairs(fsrc.emissions_per_joule or {}) do st.pollution_per_craft[pollutant] = perj * heat end
      elseif hsrc then
        -- Heat exchanger: takes joules from the factory's heat port, which must stay above its working temperature.
        add_ing(st, C.HEAT, heat)
        out.heat_min = math.max(out.heat_min or -math.huge, hsrc.min_working_temperature or 15)
      else
        return nil, who .. " has an energy source the factory cannot supply"
      end
      add_prod(st, C.fkey(fout.filter.name), steam_per_tick, true, target)
      out.steps[#out.steps + 1] = st

    elseif t == "generator" then
      local fin = fluid_box(proto, "input")
      if fluid_box(proto, "output") then return nil, who .. " returns a spent fluid (not supported)" end
      local u = call(proto, "get_fluid_usage_per_tick", q)
      local eff = attr(proto, "effectivity") or 1
      local maxout = call(proto, "get_max_power_output", q)
      if not (u and u > 0) then return nil, who .. " has no fluid usage" end
      local st = new_step(spec, nil)
      local per_unit, key, range
      if attr(proto, "burns_fluid") then
        local name = spec.fuel_fluid or (fin and fin.filter and fin.filter.name)
        local fp = name and prototypes.fluid[name]
        if not fp then return nil, who .. " needs a fuel fluid; choose the fluid it burns" end
        if not ((fp.fuel_value or 0) > 0) then return nil, name .. " has no fuel value" end
        per_unit, key = fp.fuel_value * eff, C.fkey(name)
      else
        if not (fin and fin.filter) then return nil, who .. " has no fixed input fluid" end
        local fp = prototypes.fluid[fin.filter.name]
        key = C.fkey(fp.name)
        if not ctx.produced[key] then
          return nil, who .. " needs " .. fp.name .. " made inside the plan: add boilers or heat exchangers that make it"
        end
        local temp = ctx.temps[key]
        local minI, maxI = attr(proto, "minimum_input_temperature"), attr(proto, "maximum_input_temperature")
        if minI and temp < minI - 1e-6 then return nil, string.format("%s makes %s at %.0f degrees but %s needs at least %.0f", "the plan", fp.name, temp, who, minI) end
        if maxI and temp > maxI + 1e-6 then return nil, string.format("%s makes %s at %.0f degrees but %s accepts at most %.0f", "the plan", fp.name, temp, who, maxI) end
        local usable = math.min(temp, attr(proto, "maximum_temperature") or temp)
        per_unit = (usable - fp.default_temperature) * (fp.heat_capacity or 0) * eff
        if minI or maxI then range = { min = minI or -math.huge, max = maxI or math.huge } end
      end
      if per_unit <= 0 then return nil, who .. " gets no energy from " .. key end
      local E = u * per_unit
      if maxout and E > maxout then u = maxout / per_unit; E = maxout end
      st.joules = E
      add_ing(st, key, u)
      if range then
        local rg = ctx.ranges[key] or { min = -math.huge, max = math.huge }
        rg.min, rg.max = math.max(rg.min, range.min), math.min(rg.max, range.max)
        ctx.ranges[key] = rg
      end
      out.chain = out.chain + E * spec.count
      out.steps[#out.steps + 1] = st

    elseif t == "burner-generator" then
      local burner = attr(proto, "burner_prototype")
      local maxout = call(proto, "get_max_power_output", q)
      if not (burner and maxout and maxout > 0) then return nil, who .. " has no burner or output" end
      local item, e = item_fuel(spec, burner, who)
      if not item then return nil, e end
      local st = new_step(spec, maxout)
      local per_tick = maxout / math.max(1e-9, burner.effectivity or 1) / item.fuel_value
      add_ing(st, C.key(item.name, "normal"), per_tick)
      burnt(st, item, per_tick)
      for pollutant, perj in pairs(burner.emissions_per_joule or {}) do st.pollution_per_craft[pollutant] = perj * maxout end
      out.chain = out.chain + maxout * spec.count
      out.steps[#out.steps + 1] = st
    end
  end

  -- Boilers have no electric output of their own; only turbines and burner generators carry `joules`.
  return out, nil
end

return P
