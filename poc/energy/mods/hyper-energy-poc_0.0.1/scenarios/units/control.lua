local function eq(actual, expected, label)
  assert(math.abs(actual - expected) < 0.001, label .. ": expected " .. expected .. ", got " .. actual)
end
local function inspect(label)
  log("HYPER_UNITS " .. label .. " tick=" .. game.tick .. " producer=" .. storage.generator.energy .. " consumer=" .. storage.consumer.energy .. " flow_source=" .. storage.flow_source.energy .. " flow_sink=" .. storage.flow_sink.energy)
end
script.on_init(function()
  local s=game.surfaces[1]; s.request_to_generate_chunks({0,0},2); s.force_generate_chunk_requests()
  storage.generator=assert(s.create_entity{name="hyper-poc-source",position={15,0},force="player"})
  storage.consumer=assert(s.create_entity{name="hyper-poc-sink",position={25,0},force="player"})
  assert(s.create_entity{name="medium-electric-pole",position={0,0},force="player"})
  storage.flow_source=assert(s.create_entity{name="hyper-poc-source",position={-2,0},force="player"})
  storage.flow_sink=assert(s.create_entity{name="hyper-poc-sink",position={2,0},force="player"})
  storage.generator.energy=0; storage.generator.power_production=1000
  storage.consumer.energy=6000; storage.consumer.power_usage=1000
  storage.flow_source.energy=60000; storage.flow_source.power_production=0; storage.flow_source.output_flow_limit=500
  storage.flow_sink.energy=0; storage.flow_sink.power_usage=0; storage.flow_sink.input_flow_limit=500
  inspect("initial")
end)
script.on_event(defines.events.on_tick,function(e)
  if e.tick==1 then
    inspect("one"); eq(storage.generator.energy,1000,"generated tick 1"); eq(storage.consumer.energy,5000,"consumed tick 1")
    eq(storage.flow_source.energy,59500,"flow source tick 1"); eq(storage.flow_sink.energy,500,"flow sink tick 1")
  elseif e.tick==2 then
    inspect("two"); eq(storage.generator.energy,2000,"generated tick 2"); eq(storage.consumer.energy,4000,"consumed tick 2")
    eq(storage.flow_source.energy,59000,"flow source tick 2"); eq(storage.flow_sink.energy,1000,"flow sink tick 2")
    storage.generator.power_production=0; storage.consumer.power_usage=0; storage.flow_sink.input_flow_limit=250
  elseif e.tick==3 then
    inspect("stopped and limited"); eq(storage.generator.energy,2000,"generation stopped"); eq(storage.consumer.energy,4000,"consumption stopped")
    eq(storage.flow_source.energy,58750,"flow source tick 3"); eq(storage.flow_sink.energy,1250,"flow sink tick 3")
    script.finish_test(true)
  end
end)
