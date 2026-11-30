local function check(actual, expected, label)
  assert(math.abs(actual - expected) < 0.001, label .. ": expected " .. expected .. ", got " .. actual)
end
local function report(label)
  log("HYPER_ENERGY " .. label .. " tick=" .. game.tick .. " source=" .. storage.source.energy .. " sink=" .. storage.sink.energy)
end
script.on_init(function()
  local s = game.surfaces[1]
  s.request_to_generate_chunks({0,0}, 1); s.force_generate_chunk_requests()
  storage.pole = assert(s.create_entity{name="medium-electric-pole", position={0,0}, force="player"})
  storage.source = assert(s.create_entity{name="hyper-poc-source", position={-2,0}, force="player"})
  storage.sink = assert(s.create_entity{name="hyper-poc-sink", position={2,0}, force="player"})
  storage.source.energy = 60000; storage.sink.energy = 0
  storage.source.power_production = 0; storage.sink.power_usage = 60000
  report("initial")
end)
script.on_event(defines.events.on_tick, function(e)
  if e.tick == 1 then
    check(storage.source.energy, 59000, "source after first tick"); check(storage.sink.energy, 1000, "sink after first tick"); report("first")
  elseif e.tick == 60 then
    check(storage.source.energy, 0, "source depleted"); check(storage.sink.energy, 1000, "last delivered energy"); report("depleted")
  elseif e.tick == 61 then
    check(storage.sink.energy, 0, "sink consumed last delivery"); report("empty")
    storage.source.energy = 500
  elseif e.tick == 62 then
    check(storage.source.energy, 0, "partial source depleted"); check(storage.sink.energy, 500, "partial delivery"); report("partial")
  elseif e.tick == 63 then
    check(storage.sink.energy, 0, "partial delivery consumed"); report("partial consumed")
    storage.source.energy = 60000; storage.pole.destroy()
  elseif e.tick == 64 then
    check(storage.source.energy, 60000, "disconnected source"); check(storage.sink.energy, 0, "disconnected sink"); report("disconnected")
    script.finish_test(true)
  end
end)
