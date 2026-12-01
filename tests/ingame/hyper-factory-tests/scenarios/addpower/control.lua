-- Adding and removing power equipment on a factory that already exists (what the GUI's "Power equipment" section does):
--   1. a plain gear factory pays everything from the grid;
--   2. 4 solar panels are added, their items delivered: the grid stops paying and the panels' energy is credited;
--   3. a boiler and a steam engine are added: the port layout grows a water port without losing the linked inventory;
--   4. the solar entry is removed: its panels come back through the output port.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg, rel) check(math.abs(a - b) <= (rel or 1e-6) * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local WINDOW = 600

local function en()
  local e = remote.call(HF, "info", storage.id).totals.energy or {}
  return { used = e.used or 0, grid = e.grid or 0, free = e.free or 0, generated = e.generated or 0, lost = e.lost or 0 }
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  s.freeze_daytime = true; s.daytime = 0
  local m = assert(s.create_entity({ name = "assembling-machine-1", position = { -11.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  local tags, errs = remote.call(HF, "compress_area", 1, { { -14, -3 }, { -8, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(not tags.plan.power or #tags.plan.power == 0, "no power equipment yet")
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  storage.input, storage.ports0 = info.input, info.ports
  check(info.input.get_inventory(defines.inventory.chest).insert({ name = "iron-plate", count = 2000 }) == 2000, "plates")
  say("setup done, ports=" .. info.ports)
end)

script.on_event(defines.events.on_tick, function(e)
  local s = game.surfaces.nauvis
  local inv = storage.input and storage.input.valid and storage.input.get_inventory(defines.inventory.chest)
  if e.tick == 61 then
    storage.m0 = en()
  elseif e.tick == 661 then
    local m = en()
    storage.grid_plain = m.grid - storage.m0.grid
    check(storage.grid_plain > 0 and m.free == 0, "a plain factory pays from the grid")
    local ok, err = remote.call(HF, "add_power", storage.id, { name = "solar-panel", count = 4 })
    check(ok, "add solar: " .. tostring(err))
    inv.insert({ name = "solar-panel", count = 4 })     -- the equipment the player would carry
    storage.m1 = en()
  elseif e.tick == 1321 then
    local m, info = en(), remote.call(HF, "info", storage.id)
    check(info.plan.power and #info.plan.power == 1 and info.plan.power[1].name == "solar-panel", "plan has the panels: " .. serpent.line(info.plan.power))
    -- 4 panels x 1000 J x 60 ticks = 240000 J per update. The window holds 10 or 11 updates depending on whether
    -- the update of tick 661 ran before or after the snapshot, so check for a whole number of them.
    local updates = (m.free - storage.m1.free) / 240000
    check(math.abs(updates - math.floor(updates + 0.5)) < 1e-9 and updates >= 10 and updates <= 11, "panels' energy credited: " .. updates .. " updates' worth")
    check(m.grid - storage.m1.grid < 1e-6, "the grid pays nothing once the panels carry the factory")
    check(inv.get_item_count("solar-panel") == 0, "the panels left the input port for the escrow")
    storage.ports1 = info.ports
    local ok, err = remote.call(HF, "add_power", storage.id, { name = "boiler", count = 1, fuel = "coal" })
    check(ok, "add boiler: " .. tostring(err))
    ok, err = remote.call(HF, "add_power", storage.id, { name = "steam-engine", count = 2 })
    check(ok, "add steam engines: " .. tostring(err))
  elseif e.tick == 1381 then
    local info = remote.call(HF, "info", storage.id)
    check(info.fluid_in["water/fluid"] and info.fluid_in["water/fluid"].valid, "a water port appeared: " .. serpent.line(table_size(info.fluid_in)))
    -- The two item inventories stay; each new fluid port is one more.
    check(info.ports == storage.ports1 + table_size(info.fluid_in) + table_size(info.fluid_out), "item inventories stay: " .. storage.ports1 .. " -> " .. info.ports)
    check(info.input and info.input.valid, "the linked input inventory survived the relayout")
    check(info.plan.power and #info.plan.power == 3, "three power entries: " .. serpent.line(info.plan.power))
    local ok, err = remote.call(HF, "remove_power", storage.id, 1)    -- the panels
    check(ok, "remove: " .. tostring(err))
  elseif e.tick == 1441 then
    local info = remote.call(HF, "info", storage.id)
    check(#info.plan.power == 2, "panels removed from the plan: " .. serpent.line(info.plan.power))
    local out = info.output.get_inventory(defines.inventory.chest)
    check(out.get_item_count("solar-panel") == 4, "the 4 panels came back through the output port, got " .. out.get_item_count("solar-panel"))
    check(info.plan.escrow, "escrow still present")
    say("RESULT grid_plain=" .. storage.grid_plain .. " ports " .. storage.ports0 .. " -> " .. storage.ports1 .. " -> " .. info.ports)
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
