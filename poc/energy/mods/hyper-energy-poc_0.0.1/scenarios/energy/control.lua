local function observation(label)
  log("HYPER_ENERGY " .. label .. " tick=" .. game.tick .. " source=" .. storage.source.energy .. " sink=" .. storage.sink.energy)
end
script.on_init(function()
  local surface = game.surfaces[1]
  surface.request_to_generate_chunks({0, 0}, 1)
  surface.force_generate_chunk_requests()
  storage.pole = surface.create_entity{name="medium-electric-pole", position={0,0}, force="player"}
  storage.source = surface.create_entity{name="hyper-poc-source", position={-2,0}, force="player"}
  storage.sink = surface.create_entity{name="hyper-poc-sink", position={2,0}, force="player"}
  assert(storage.pole and storage.source and storage.sink, "entity placement failed")
  storage.source.energy = 60000
  storage.sink.energy = 0
  storage.source.power_production = 0
  storage.sink.power_usage = 60000
  observation("initial")
end)
script.on_event(defines.events.on_tick, function(e)
  if e.tick == 1 or e.tick == 2 or e.tick == 60 or e.tick == 120 then observation("connected") end
  if e.tick == 120 then storage.source.energy = 0; storage.pole.destroy(); observation("disconnected") end
  if e.tick == 121 or e.tick == 180 or e.tick == 240 then observation("blackout") end
  if e.tick == 240 then script.finish_test(true) end
end)
