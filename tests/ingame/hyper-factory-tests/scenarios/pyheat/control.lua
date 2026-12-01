-- Pyanodons heat machine: Py turns the electric furnace into a heat machine (500 degrees minimum). A heated
-- furnace smelts once, is compressed, and the factory gets a heat port fed by a heat interface at 1000 degrees.
-- Checks: a heat port exists, crafts happen, and the heat used per craft is the machine's energy:
-- usage * (1 + consumption) * surcharge / rate.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local MACHINE = "electric-furnace"

local function pick_recipe(proto)
  local names = {}
  for name, r in pairs(prototypes.recipe) do
    local ok = false
    for _, c in pairs(r.categories or {}) do if proto.crafting_categories[c] then ok = true end end
    if ok and not r.hidden and #r.ingredients > 0 then
      for _, ing in pairs(r.ingredients) do if ing.type ~= "item" then ok = false end end
      if ok then names[#names + 1] = name end
    end
  end
  table.sort(names)
  return names[1]
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered({ area = { { -40, -40 }, { 40, 40 } } })) do if e.type ~= "character" then e.destroy() end end
  game.forces.player.enable_all_recipes()
  local proto = prototypes.entity[MACHINE]
  check(proto.heat_energy_source_prototype, MACHINE .. " is not a heat machine in this mod set")
  local recipe = assert(pick_recipe(proto), "no item-only recipe for " .. MACHINE)
  local m = assert(s.create_entity({ name = MACHINE, position = { -10, 0 }, force = "player" }))
  local r = prototypes.recipe[recipe]
  for _, ing in pairs(r.ingredients) do
    m.get_inventory(defines.inventory.crafter_input).insert({ name = ing.name, count = math.ceil(ing.amount) * 2 })
  end
  storage.furnace, storage.recipe = m, recipe
  say("furnace placed for " .. recipe .. ", heating it until it picks the recipe")
end)

local function setup_factory()
  local s = game.surfaces.nauvis
  local m = storage.furnace
  local box = m.bounding_box
  local area = { { box.left_top.x - 0.5, box.left_top.y - 0.5 }, { box.right_bottom.x + 0.5, box.right_bottom.y + 0.5 } }
  local tags, errs = remote.call(HF, "compress_area", 1, area, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  local st = tags.plan.steps[1]
  check(st.heat_power and st.heat_power > 0, "heat step recorded: " .. serpent.line(st))
  storage.speed, storage.heat_power = st.speed, st.heat_power
  local pos = { 20.5, 0.5 }
  storage.id = remote.call(HF, "place", 1, pos, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 7 }, force = "player" })
  local src = s.create_entity({ name = "hyper-test-source", position = { 29, 7 }, force = "player" })
  src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  check(info.heat and info.heat.valid, "factory has a heat port")
  -- A heat interface right outside the heat port, kept at 1000 degrees.
  local hp = info.heat.position
  storage.source = assert(s.create_entity({ name = "heat-interface", position = { hp.x - 1, hp.y }, force = "player" }))
  storage.source.temperature = 1000
  local inv = info.input.get_inventory(defines.inventory.chest)
  for _, ing in pairs(prototypes.recipe[storage.recipe].ingredients) do
    inv.insert({ name = ing.name, count = math.ceil(ing.amount) * 200 })
  end
  local r = prototypes.recipe[storage.recipe]
  storage.check_tick = game.tick + math.ceil(r.energy / st.speed * 60 * 20) + 600
  say(string.format("factory placed, %.2f s per craft, checking at tick %d", r.energy / st.speed, storage.check_tick))
end

script.on_event(defines.events.on_tick, function(e)
  if storage.source and storage.source.valid then storage.source.temperature = 1000 end
  if storage.furnace and storage.furnace.valid and not storage.id then
    storage.furnace.temperature = 1000
    if e.tick >= 30 then
      check(storage.furnace.get_recipe() or storage.furnace.previous_recipe, "furnace did not pick a recipe")
      setup_factory()
    end
    return
  end
  if e.tick ~= storage.check_tick then return end
  local info = remote.call(HF, "info", storage.id)
  local r = prototypes.recipe[storage.recipe]
  local ing = r.ingredients[1]
  local crafts = (info.totals.consumed[ing.name .. "/normal"] or 0) / ing.amount
  check(crafts > 0, "no crafts, status " .. tostring(info.status) .. " heat port " .. tostring(info.heat.temperature))
  local rate = storage.speed / (r.energy * 60)
  local per = storage.heat_power * 1.1 / rate
  local used = info.totals.consumed["heat/heat"] or 0
  check(math.abs(used - crafts * per) < 1e-6 * math.max(1, used), string.format("heat per craft %.1f vs %.1f", used / crafts, per))
  say(string.format("RESULT recipe=%s crafts=%.0f heat_per_craft=%.0f J port=%.1f degrees status=%s",
    storage.recipe, crafts, per, info.heat.temperature, tostring(info.status)))
  say("ASSERTIONS PASSED")
  script.finish_test(true)
end)
