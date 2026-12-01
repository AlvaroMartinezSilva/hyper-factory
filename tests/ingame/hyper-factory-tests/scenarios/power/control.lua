-- Generators inside a factory: a boiler and two steam engines power two gear assemblers. The factory must make
-- its own electricity from coal and water, take nothing from the grid, and keep exact ledgers:
--   coal burned * 4 MJ == electricity generated  (boiler and engine efficiency are 1)
--   water used * 30 kJ == electricity generated  (165 C steam from 15 C water at 0.2 kJ per unit and degree)
--   grid + generated == used + stored reserve + lost
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg, rel) check(math.abs(a - b) <= (rel or 1e-3) * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local END = 1800

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  for i = 0, 1 do
    local m = assert(s.create_entity({ name = "assembling-machine-1", position = { -18.5 + i * 4, 0.5 }, force = "player" }))
    m.set_recipe("iron-gear-wheel")
  end
  local boiler = assert(s.create_entity({ name = "boiler", position = { -8.5, 0 }, direction = defines.direction.north, force = "player" }))
  boiler.get_fuel_inventory().insert({ name = "coal", count = 5 })  -- the fuel it holds tells the compiler what it burns
  for i = 0, 1 do
    assert(s.create_entity({ name = "steam-engine", position = { -8.5, -3.5 - i * 5 }, direction = defines.direction.north, force = "player" }))
  end
  for _, n in ipairs({ "water", "steam" }) do
    local fp = prototypes.fluid[n]
    say(string.format("DIAG fluid %s heat_capacity=%s default_temperature=%s max_temperature=%s", n, tostring(fp.heat_capacity), tostring(fp.default_temperature), tostring(fp.max_temperature)))
  end
  local tags, errs = remote.call(HF, "compress_area", 1, { { -21, -12 }, { -6, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(tags.plan.power and #tags.plan.power == 2, "boiler and engine recorded: " .. serpent.line(tags.plan.power))

  local pos = { 20.5, 0.5 }
  storage.id = remote.call(HF, "place", 1, pos, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e9

  local info = remote.call(HF, "info", storage.id)
  check(info.status ~= nil and not tostring(info.status):find("invalid"), "status " .. tostring(info.status))
  local water = info.fluid_in["water/fluid"]
  check(water, "water port: " .. serpent.line(info.fluid_in))
  local d = { x = water.position.x - pos[1], y = water.position.y - pos[2] }
  local pipe = assert(s.create_entity({ name = "infinity-pipe", force = "player",
    position = { water.position.x + (d.x > 1 and 1 or d.x < -1 and -1 or 0), water.position.y + (d.y > 1 and 1 or d.y < -1 and -1 or 0) } }))
  pipe.set_infinity_pipe_filter({ name = "water", percentage = 1, mode = "at-least" })
  check(#water.get_fluid_box_neighbours(1) >= 1, "water port is not connected to its pipe")
  local inv = info.input.get_inventory(defines.inventory.chest)
  storage.coal0 = inv.get_item_count("coal"); storage.plate0 = inv.get_item_count("iron-plate")
  storage.fed_coal = inv.insert({ name = "coal", count = 50 })
  storage.fed_plates = inv.insert({ name = "iron-plate", count = 400 })
  storage.input = info.input
  say("setup done, water port and " .. storage.fed_coal .. " coal")
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick ~= END then return end
  local info = remote.call(HF, "info", storage.id)
  local c, p, en = info.totals.consumed, info.totals.produced, info.totals.energy
  say("DIAG status=" .. tostring(info.status) .. " energy=" .. serpent.line(en) .. " consumed=" .. serpent.line(c) .. " produced=" .. serpent.line(p)
    .. " last=" .. serpent.line(info.last) .. " pool=" .. serpent.line(info.pool) .. " reserve=" .. tostring(info.reserve) .. " power=" .. serpent.line(info.plan.power))
  for i, st in ipairs(info.compiled.steps) do
    say("DIAG step " .. i .. " rate=" .. st.rate .. " e=" .. st.energy_per_craft .. " joules=" .. tostring(st.joules) .. " ing=" .. serpent.line(st.ingredients) .. " prod=" .. serpent.line(st.products))
  end
  say("DIAG power=" .. serpent.line(info.compiled.power) .. " cap=" .. serpent.line(info.compiled.cap) .. " internal=" .. serpent.line(info.compiled.internal))
  local plates = c["iron-plate/normal"] or 0
  check(plates > 0, "no gears made, status " .. tostring(info.status))
  near(p["iron-gear-wheel/normal"] or 0, plates / 2, "one gear per two plates")
  check(en.generated > 0, "nothing generated")
  check(en.grid < 1e-6, "the grid had to pay " .. en.grid .. " J although the generators cover the load")
  -- 2 assemblers at 75 kW plus the 10 % surcharge; the generators may only run ahead by the reserve slack.
  near(en.used, 2 * 75000 / 60 * 1.1 * (e.tick - 1) , "energy used by the assemblers", 0.15)
  local reserve = info.reserve or 0
  near(en.grid + en.free + en.generated, en.used + reserve + en.lost, "energy conservation", 1e-6)
  -- Independent ledgers from game constants.
  local coal = c["coal/normal"] or 0
  -- Steam still waiting in the internal buffer carries energy that no engine has turned into electricity yet.
  local steam_left = (info.pool["steam/fluid"] or 0) * 30000
  near(coal * 4e6, en.generated + steam_left, "coal burned vs electricity plus steam in stock", 1e-6)
  near((c["water/fluid"] or 0) * 30000, en.generated + steam_left, "water used vs electricity plus steam in stock", 1e-6)
  near((p["steam/fluid"] or 0) - (c["steam/fluid"] or 0), info.pool["steam/fluid"] or 0, "steam ledger", 1e-6)
  local inv = storage.input.get_inventory(defines.inventory.chest)
  local taken = storage.coal0 + storage.fed_coal - inv.get_item_count("coal")
  check(taken >= coal - 1e-9 and taken - coal < 1, string.format("coal ledger: taken %d burned %.4f", taken, coal))
  check(storage.plate0 + storage.fed_plates - inv.get_item_count("iron-plate") == plates, "plate ledger")
  say(string.format("RESULT gears=%d coal=%.4f generated=%.0f used=%.0f grid=%.0f reserve=%.0f lost=%.0f status=%s",
    p["iron-gear-wheel/normal"] or 0, coal, en.generated, en.used, en.grid, reserve, en.lost, tostring(info.status)))
  say("ASSERTIONS PASSED")
  script.finish_test(true)
end)
