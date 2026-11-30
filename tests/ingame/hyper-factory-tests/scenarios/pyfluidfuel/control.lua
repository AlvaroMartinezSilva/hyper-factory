-- Pyanodons fluid fuel: a glassworks (burns any fuel fluid, unfiltered fuel box) is filled with a fuel fluid,
-- compressed and run. Checks that the fuel fluid gets its own input port and that the fuel burned per craft
-- matches the machine's energy: usage * (1 + consumption) / effectivity * surcharge / rate / fuel value.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end

local function pick_recipe(machine)
  local cats = machine.crafting_categories
  local names = {}
  for name, r in pairs(prototypes.recipe) do
    local ok = false
    for _, c in pairs(r.categories or {}) do if cats[c] then ok = true end end
    if ok and not r.hidden and #r.ingredients > 0 then names[#names + 1] = name end
  end
  table.sort(names)
  return names[1]
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 4); s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered({ area = { { -40, -40 }, { 40, 40 } } })) do if e.type ~= "character" then e.destroy() end end
  local force = game.forces.player
  force.enable_all_recipes()
  local proto = prototypes.entity["glassworks-mk01"]
  local recipe = assert(pick_recipe(proto), "no glassworks recipe")
  local m = assert(s.create_entity({ name = "glassworks-mk01", position = { 0, 0 }, force = "player" }))
  assert(m.set_recipe(recipe))
  -- Fill its fuel box with natural gas (a Py fuel fluid).
  local fuel = "natural-gas"
  local put = m.insert_fluid({ name = fuel, amount = 100 })
  check(put > 0, "could not fill " .. fuel .. " into the glassworks")
  local box = m.prototype.selection_box
  local area = { { box.left_top.x - 0.5, box.left_top.y - 0.5 }, { box.right_bottom.x + 0.5, box.right_bottom.y + 0.5 } }
  local tags, errs = remote.call(HF, "compress_area", 1, area, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  local st = tags.plan.steps[1]
  check(st.fuel_fluid == fuel, "fuel fluid recorded: " .. serpent.line(st))
  storage.recipe, storage.fuel = recipe, fuel
  storage.speed, storage.fuel_power = st.speed, st.fuel_power

  local pos = { 20.5, 0.5 }
  storage.id = remote.call(HF, "place", 1, pos, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 7 }, force = "player" })
  local src = s.create_entity({ name = "hyper-test-source", position = { 29, 7 }, force = "player" })
  src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  check(info.fluid_in[fuel .. "/fluid"], "fuel fluid has an input port: " .. serpent.line(info.fluid_in))
  -- Infinity pipes on every fluid input, items into the input port.
  for k, port in pairs(info.fluid_in) do
    local name = k:match("^(.*)/")
    local d = { port.position.x - pos[1], port.position.y - pos[2] }
    local out = { port.position.x + (d[1] > 1 and 1 or d[1] < -1 and -1 or 0), port.position.y + (d[2] > 1 and 1 or d[2] < -1 and -1 or 0) }
    local pipe = assert(s.create_entity({ name = "infinity-pipe", position = out, force = "player" }))
    -- Supply each fluid at the lowest temperature the recipe accepts (Py molten glass needs heat).
    local temp = prototypes.fluid[name].default_temperature
    for _, ing in pairs(prototypes.recipe[recipe].ingredients) do
      if ing.name == name and ing.minimum_temperature then temp = math.max(temp, ing.minimum_temperature) end
    end
    pipe.set_infinity_pipe_filter({ name = name, percentage = 1, mode = "at-least", temperature = temp })
  end
  local inv = info.input.get_inventory(defines.inventory.chest)
  for _, ing in pairs(prototypes.recipe[recipe].ingredients) do
    if ing.type == "item" then inv.insert({ name = ing.name, count = math.ceil(ing.amount) * 50 }) end
  end
  local r = prototypes.recipe[recipe]
  storage.check_tick = math.ceil(r.energy / st.speed * 60 * 3) + 300
  say(string.format("recipe %s, %.2f s per craft, checking at tick %d", recipe, r.energy / st.speed, storage.check_tick))
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick ~= storage.check_tick then return end
  local info = remote.call(HF, "info", storage.id)
  local r = prototypes.recipe[storage.recipe]
  local crafts = info.last and 0 or 0
  for _, ing in pairs(r.ingredients) do
    local k = ing.type == "fluid" and (ing.name .. "/fluid") or (ing.name .. "/normal")
    if ing.name ~= storage.fuel then crafts = (info.totals.consumed[k] or 0) / ing.amount break end
  end
  local fl = {}
  for k, port in pairs(info.fluid_in) do fl[k] = port.get_fluid_segment_fluid and port.has_fluid_segment(1) and port.get_fluid_segment_fluid(1) or port.get_fluid(1) end
  check(crafts > 0, "no crafts, status " .. tostring(info.status) .. " " .. serpent.line({ compiled_steps = info.compiled.steps, levels = info.compiled.levels, cap = info.compiled.cap, internal = info.compiled.internal, credit = info.credit, totals = info.totals, last = info.last, progress = info.progress, pool = info.pool, fluids = fl, items = info.input.get_inventory(defines.inventory.chest).get_contents(), ings = prototypes.recipe[storage.recipe].ingredients }))
  local rate = storage.speed / (r.energy * 60)
  local per = storage.fuel_power * 1.1 / rate / prototypes.fluid[storage.fuel].fuel_value
  local burned = info.totals.consumed[storage.fuel .. "/fluid"] or 0
  check(math.abs(burned - crafts * per) < 1e-6 * math.max(1, burned), string.format("fuel per craft %.6f vs %.6f", burned / crafts, per))
  say(string.format("RESULT recipe=%s crafts=%.0f fuel_per_craft=%.4f status=%s", storage.recipe, crafts, per, tostring(info.status)))
  say("ASSERTIONS PASSED")
  script.finish_test(true)
end)
