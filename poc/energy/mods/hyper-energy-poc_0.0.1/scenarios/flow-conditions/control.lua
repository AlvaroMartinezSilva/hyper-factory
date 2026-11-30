local function obs(label)
  local src,dst=storage.src,storage.dst
  log("HYPER_FLOW "..label.." tick="..game.tick.." source="..src.energy.." sink="..dst.energy.." out="..src.output_flow_limit.." in="..dst.input_flow_limit.." srcmode="..src.electric_interface_mode.." dstmode="..dst.electric_interface_mode)
end
script.on_init(function()
  local s=game.surfaces[1];s.request_to_generate_chunks({0,0},1);s.force_generate_chunk_requests()
  storage.src=assert(s.create_entity{name="hyper-poc-source",position={-2,0},force="player"})
  storage.dst=assert(s.create_entity{name="hyper-poc-sink",position={2,0},force="player"})
  storage.src.energy=60000;storage.src.power_production=0;storage.src.output_flow_limit=500
  storage.dst.energy=0;storage.dst.power_usage=0;storage.dst.input_flow_limit=250
  obs("created-before-pole")
end)
script.on_event(defines.events.on_tick,function(e)
  if e.tick==2 then
    storage.pole=assert(game.surfaces[1].create_entity{name="medium-electric-pole",position={0,0},force="player"})
    obs("pole-created")
  elseif e.tick==3 or e.tick==5 then obs("network-before-mode")
  elseif e.tick==6 then
    storage.src.electric_interface_mode=defines.electric_interface_mode.primary_output
    storage.dst.electric_interface_mode=defines.electric_interface_mode.primary_input
    obs("primary-set")
  elseif e.tick==7 or e.tick==9 then obs("primary-running")
  elseif e.tick==10 then
    storage.src.electric_interface_mode=defines.electric_interface_mode.secondary_output
    storage.dst.electric_interface_mode=defines.electric_interface_mode.secondary_input
    obs("secondary-set")
  elseif e.tick==11 or e.tick==13 then obs("secondary-running")
  elseif e.tick==14 then storage.pole.destroy();obs("disconnected")
  elseif e.tick==15 then
    storage.pole=assert(game.surfaces[1].create_entity{name="medium-electric-pole",position={0,0},force="player"});obs("reconnected")
  elseif e.tick==16 or e.tick==20 then obs("reconnect-running")
  elseif e.tick==21 then
    local s=game.surfaces[1]
    storage.late_src=assert(s.create_entity{name="hyper-poc-source",position={18,0},force="player"})
    storage.late_dst=assert(s.create_entity{name="hyper-poc-sink",position={22,0},force="player"})
    storage.late_src.energy=60000;storage.late_src.power_production=0;storage.late_src.output_flow_limit=500
    storage.late_dst.energy=0;storage.late_dst.power_usage=0;storage.late_dst.input_flow_limit=250
    storage.late_pole=assert(s.create_entity{name="medium-electric-pole",position={20,0},force="player"})
  elseif e.tick==22 or e.tick==25 then
    log("HYPER_FLOW late-created tick="..game.tick.." source="..storage.late_src.energy.." sink="..storage.late_dst.energy.." out="..storage.late_src.output_flow_limit.." in="..storage.late_dst.input_flow_limit)
    if e.tick==25 then script.finish_test(true) end
  end
end)
