-- Power export under Pyanodons with real entities: a Py wind turbine (hawt-turbine-mk01, 100 kW times the surface's
-- py-wind-speed, fixed at 60 here: 6 MW) is compressed into a factory whose building is the only source of a network
-- with two real radars. The radars must run on the factory's wind power and the network must show the factory
-- supplying exactly what they use (the rest of the wind is lost, as with a native turbine without demand).
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg, rel) check(math.abs(a - b) <= (rel or 1e-3) * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local OUT = "hyper-factory-power-output"
local START, WINDOW = 301, 1200

local function stat(name, kind)
  local st = storage.pole.electric_network_statistics
  return (kind == "out" and st.output_counts[name] or st.input_counts[name]) or 0
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  assert(s.create_entity({ name = "hawt-turbine-mk01", position = { -10.5, 0.5 }, force = "player" }))
  local tags, errs = remote.call(HF, "compress_area", 1, { { -15, -5 }, { -6, 5 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  check(remote.call(HF, "set_export", storage.id, true), "export on")
  storage.pole = assert(s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" }))
  storage.radars = {}
  for i = 0, 1 do storage.radars[#storage.radars + 1] = assert(s.create_entity({ name = "radar", position = { 28.5 + i * 3.5, 8.5 }, force = "player" })) end
end)

script.on_event(defines.events.on_tick, function(e)
  local s = game.surfaces.nauvis
  if e.tick == 1 then
    -- Py resets these in its own on_init, which runs after the scenario's.
    s.set_property("py-wind-speed-variance", 0)
    s.set_property("py-wind-speed", 60)
  elseif e.tick == START then
    storage.out0, storage.radar0 = stat(OUT, "out"), stat("radar", "in")
  elseif e.tick == START + WINDOW then
    local exported = (stat(OUT, "out") - storage.out0) / WINDOW
    local radars = (stat("radar", "in") - storage.radar0) / WINDOW
    local want = 0
    for _, r in ipairs(storage.radars) do want = want + r.prototype.energy_usage + (r.prototype.electric_energy_source_prototype.drain or 0) end
    say(string.format("Py wind export: network got %.1f J/tick from the factory, radars used %.1f J/tick (want %.1f)", exported, radars, want))
    for _, r in ipairs(storage.radars) do check(r.status == defines.entity_status.working, "radar works on Py wind: status " .. r.status) end
    near(radars, want, "radars fully powered", 0.02)
    near(exported, radars, "the factory supplied what the radars used", 0.02)
    local en = remote.call(HF, "info", storage.id).totals.energy
    say(string.format("RESULT wind credited %.0f J, exported %.0f J, lost %.0f J", en.free or 0, en.exported or 0, en.lost or 0))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
