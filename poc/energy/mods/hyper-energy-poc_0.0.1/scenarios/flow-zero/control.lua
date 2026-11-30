local function show(label)
  log("HYPER_FLOW_ZERO "..label.." tick="..game.tick.." source="..storage.src.energy.." sink="..storage.dst.energy.." out="..storage.src.output_flow_limit.." in="..storage.dst.input_flow_limit)
end
script.on_init(function()
 local s=game.surfaces[1];s.request_to_generate_chunks({0,0},1);s.force_generate_chunk_requests()
 storage.src=assert(s.create_entity{name="hyper-poc-source",position={-2,0},force="player"});storage.dst=assert(s.create_entity{name="hyper-poc-sink",position={2,0},force="player"})
 storage.src.energy=60000;storage.src.power_production=0;storage.src.output_flow_limit=0
 storage.dst.energy=0;storage.dst.power_usage=0;storage.dst.input_flow_limit=0
 storage.src.electric_interface_mode=defines.electric_interface_mode.primary_output;storage.dst.electric_interface_mode=defines.electric_interface_mode.primary_input
 assert(s.create_entity{name="medium-electric-pole",position={0,0},force="player"});show("initial")
end)
script.on_event(defines.events.on_tick,function(e)
 if e.tick==1 or e.tick==10 then show("observed") end
 if e.tick==10 then script.finish_test(true) end
end)
