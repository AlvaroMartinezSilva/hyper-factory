-- Pyanodons wind: a hawt-turbine-mk01 is a solar-panel prototype (100 kW, performance 1 at day AND night) scaled by
-- the surface property py-wind-speed. One turbine runs natively next to an accumulator, an identical one is
-- compressed into a factory; at night, with the wind fixed at 60 (variance 0 stops Py's own random walk), both must
-- deliver 100 kW x 0.60 = 1000 J per tick.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg, rel) check(math.abs(a - b) <= (rel or 1e-6) * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
-- py-wind-speed defaults to 1 (not 100 like solar-power), so a wind of 60 gives 60 x 100 kW = 6 MW = 100000 J per tick.
local TURBINE, WIND, EXPECTED = "hawt-turbine-mk01", 60, 100000
local START, WINDOW = 61, 600

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  s.freeze_daytime = true; s.daytime = 0.5       -- deep night: wind must not care

  -- Native side: turbine, a substation to connect it, an accumulator to collect the energy.
  assert(s.create_entity({ name = TURBINE, position = { -30.5, 0.5 }, force = "player" }), "native turbine")
  storage.pole = assert(s.create_entity({ name = "substation", position = { -25, 0 }, force = "player" }))
  -- A sink that eats everything, so the turbine never stops for lack of room; its output is read from the network's
  -- production statistics (a buffer would saturate and also swallow the turbine's own 5 MJ startup charge).
  storage.sink = assert(s.create_entity({ name = "hyper-test-sink", position = { -23, 3 }, force = "player" }))

  -- Compressed side: the same turbine alone in its area (a factory made only of power equipment).
  assert(s.create_entity({ name = TURBINE, position = { -10.5, 0.5 }, force = "player" }), "turbine to compress")
  local tags, errs = remote.call(HF, "compress_area", 1, { { -15, -5 }, { -6, 5 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(tags.plan.power and #tags.plan.power == 1 and tags.plan.power[1].name == TURBINE, "the turbine is recorded: " .. serpent.line(tags.plan.power))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  local src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  local free = info.compiled and info.compiled.power and info.compiled.power.free
  check(free and #free == 1, "one free source compiled: " .. serpent.line(free))
  say("compiled free source " .. serpent.line(free))
  check(free[1].property == "py-wind-speed", "reads the wind property: " .. tostring(free[1].property))
  check(free[1].at_day == 1 and free[1].at_night == 1, "same performance at night")
  near(free[1].per_tick, 100000 / 60, "turbine power per tick", 1e-6)
  say("setup done, wind=" .. tostring(s.get_property("py-wind-speed")))
end)

local function energy() return (remote.call(HF, "info", storage.id).totals.energy or {}).free or 0 end

script.on_event(defines.events.on_tick, function(e)
  local s = game.surfaces.nauvis
  if e.tick == 1 then
    -- Py resets these in its own on_init, which runs after the scenario's, so they are set on the first tick.
    s.set_property("py-wind-speed-variance", 0)
    s.set_property("py-wind-speed", WIND)
  end
  if e.tick == START then
    storage.free0, storage.acc0 = energy(), storage.pole.electric_network_statistics.output_counts[TURBINE] or 0
  elseif e.tick == START + WINDOW then
    check(s.get_property("py-wind-speed") == WIND, "the wind stayed fixed: " .. s.get_property("py-wind-speed"))
    -- In the statistics the producer is listed under output_counts (what the network received from it).
    local native = ((storage.pole.electric_network_statistics.output_counts[TURBINE] or 0) - storage.acc0) / WINDOW
    near(native, EXPECTED, "native turbine J per tick", 1e-3)
    -- 60000 J per update, 10 or 11 updates in the window depending on where its tick falls.
    local updates = (energy() - storage.free0) / (EXPECTED * 60)
    check(math.abs(updates - math.floor(updates + 0.5)) < 1e-9 and updates >= 10 and updates <= 11, "factory credit is whole updates of 1000 J per tick: " .. updates)
    say(string.format("RESULT native=%.3f J/tick factory=%d updates of %d J", native, updates, EXPECTED * 60))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
