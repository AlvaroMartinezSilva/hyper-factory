-- Power export with real entities. A boiler and a steam engine are compressed into a factory that makes nothing
-- else. Its building is the only power source of a network with two real radars. With export on, the radars must
-- run on the factory's power; the network's statistics must show the factory handing over what they use; the coal
-- burned (4 MJ each, boiler and engine efficiency 1) must match the electricity exported, so the generators burn
-- only what the radars take. With export off the radars must run out of power.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg, rel) check(math.abs(a - b) <= (rel or 1e-3) * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local OUT = "hyper-factory-power-output"
local START, WINDOW = 301, 1800
local OFF_AT = START + WINDOW + 1
local END = OFF_AT + 600

local function stat(name, kind)
  local st = storage.pole.electric_network_statistics
  return (kind == "out" and st.output_counts[name] or st.input_counts[name]) or 0
end

local function totals()
  local info = remote.call(HF, "info", storage.id)
  local en = info.totals.energy or {}
  return { coal = info.totals.consumed["coal/normal"] or 0, generated = en.generated or 0, exported = en.exported or 0,
           steam = (info.pool or {})["steam/fluid"] or 0, info = info }
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  local boiler = assert(s.create_entity({ name = "boiler", position = { -8.5, 0 }, direction = defines.direction.north, force = "player" }))
  boiler.get_fuel_inventory().insert({ name = "coal", count = 5 })
  assert(s.create_entity({ name = "steam-engine", position = { -8.5, -3.5 }, direction = defines.direction.north, force = "player" }))
  local tags, errs = remote.call(HF, "compress_area", 1, { { -12, -8 }, { -5, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  local pos = { 20.5, 0.5 }
  storage.id = remote.call(HF, "place", 1, pos, "player", tags)
  local ok, err = remote.call(HF, "set_export", storage.id, true)
  check(ok, "export on: " .. tostring(err))
  -- The factory's own network: a substation reaching the building and two radars, nothing else.
  storage.pole = assert(s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" }))
  storage.radars = {}
  for i = 0, 1 do storage.radars[#storage.radars + 1] = assert(s.create_entity({ name = "radar", position = { 28.5 + i * 3.5, 8.5 }, force = "player" })) end
  local info = remote.call(HF, "info", storage.id)
  local water = info.fluid_in["water/fluid"]
  check(water, "water port: " .. serpent.line(info.fluid_in))
  local d = { x = water.position.x - pos[1], y = water.position.y - pos[2] }
  local pipe = assert(s.create_entity({ name = "infinity-pipe", force = "player",
    position = { water.position.x + (d.x > 1 and 1 or d.x < -1 and -1 or 0), water.position.y + (d.y > 1 and 1 or d.y < -1 and -1 or 0) } }))
  pipe.set_infinity_pipe_filter({ name = "water", percentage = 1, mode = "at-least" })
  check(info.input.get_inventory(defines.inventory.chest).insert({ name = "coal", count = 200 }) == 200, "coal fed")
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick == START then
    storage.t0 = totals()
    storage.out0, storage.radar0 = stat(OUT, "out"), stat("radar", "in")
  elseif e.tick == START + WINDOW then
    local t = totals()
    local exported_stat = (stat(OUT, "out") - storage.out0) / WINDOW
    local radars = (stat("radar", "in") - storage.radar0) / WINDOW
    local want = 0
    for _, r in ipairs(storage.radars) do want = want + r.prototype.energy_usage + (r.prototype.electric_energy_source_prototype.drain or 0) end
    say(string.format("export ON: network got %.1f J/tick from the factory, radars used %.1f J/tick (they want %.1f)", exported_stat, radars, want))
    for _, r in ipairs(storage.radars) do check(r.status == defines.entity_status.working, "radar works on exported power: status " .. r.status) end
    near(radars, want, "radars fully powered", 0.02)
    near(exported_stat, radars, "the factory supplied what the radars used", 0.02)
    -- Coal and electricity: whatever the factory exported came from coal it burned (steam still in the buffer
    -- carries 30 kJ per unit that no engine has turned into electricity yet).
    local coal = t.coal - storage.t0.coal
    local generated = t.generated - storage.t0.generated
    local exported = t.exported - storage.t0.exported
    local steam = (t.steam - storage.t0.steam) * 30000
    near(coal * 4e6, generated + steam, "coal burned vs electricity plus steam", 1e-3)
    near(exported / WINDOW, exported_stat, "factory ledger vs network statistics", 0.05)
    check(generated / WINDOW < 900000 / 60 * 0.9, "the steam engine did not run flat out for a smaller load: " .. generated / WINDOW)
    say(string.format("RESULT coal=%.3f generated=%.0f exported=%.0f J in %d ticks (%.1f kW), engine max 900 kW",
      coal, generated, exported, WINDOW, exported / WINDOW * 60 / 1000))
    remote.call(HF, "set_export", storage.id, false)
  elseif e.tick == END then
    local info = remote.call(HF, "info", storage.id)
    check(not (info.exporter and info.exporter.valid), "the power output is gone when export is off")
    for _, r in ipairs(storage.radars) do
      check(r.status ~= defines.entity_status.working, "radar without power once export is off: status " .. r.status)
    end
    say("export OFF: radars stopped")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
