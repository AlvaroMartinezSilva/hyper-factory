local function report(label)
  log("HYPER_GENERATION " .. label .. " tick=" .. game.tick .. " source=" .. storage.source.energy .. " sink=" .. storage.sink.energy)
end
script.on_init(function()
  local s = game.surfaces[1]; s.request_to_generate_chunks({0,0}, 1); s.force_generate_chunk_requests()
  storage.pole = assert(s.create_entity{name="medium-electric-pole", position={0,0}, force="player"})
  storage.source = assert(s.create_entity{name="hyper-poc-source", position={-2,0}, force="player"})
  storage.sink = assert(s.create_entity{name="hyper-poc-sink", position={2,0}, force="player"})
  storage.source.energy = 0; storage.sink.energy = 0
  storage.source.power_production = 60000; storage.sink.power_usage = 60000
  report("initial")
end)
script.on_event(defines.events.on_tick, function(e)
  if e.tick == 1 or e.tick == 2 or e.tick == 60 then report("generating") end
  if e.tick == 60 then storage.source.power_production = 0; report("stopped") end
  if e.tick == 61 or e.tick == 62 then report("after stop") end
  if e.tick == 62 then script.finish_test(true) end
end)
