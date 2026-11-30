local function ready(e,name)
 local inv=e.get_inventory(defines.inventory.crafter_output)
 return inv.get_item_count{name=name,quality="normal"}
end
script.on_init(function()
 local s=game.surfaces.nauvis;s.request_to_generate_chunks({0,0},2);s.force_generate_chunk_requests()
 assert(s.create_entity{name="medium-electric-pole",position={0,0},force="player"})
 local src=assert(s.create_entity{name="hyper-vertical-source",position={-2,0},force="player"})
 local gear=assert(s.create_entity{name="assembling-machine-1",position={0,-4},force="player"})
 local belt=assert(s.create_entity{name="assembling-machine-1",position={4,0},force="player"})
 game.forces.player.recipes["iron-gear-wheel"].enabled=true;game.forces.player.recipes["transport-belt"].enabled=true
 assert(gear.set_recipe("iron-gear-wheel") and belt.set_recipe("transport-belt"))
 local gi=gear.get_inventory(defines.inventory.crafter_input);local bi=belt.get_inventory(defines.inventory.crafter_input)
 assert(gi.insert{name="iron-plate",count=2}==2)
 assert(bi.insert{name="iron-plate",count=1}==1 and bi.insert{name="iron-gear-wheel",count=1}==1)
 src.energy=300000;gear.energy=0;belt.energy=0
 storage.test={src=src,gear=gear,belt=belt}
end)
script.on_event(defines.events.on_tick,function(e)
 local st=storage.test
 if ready(st.gear,"iron-gear-wheel")==1 and ready(st.belt,"transport-belt")==2 then
  local remaining=st.src.energy+st.gear.energy+st.belt.energy
  local spent=300000-remaining
  log("HYPER_NATIVE_BASELINE tick="..e.tick.." spent_joules="..spent.." source="..st.src.energy.." gear_buffer="..st.gear.energy.." belt_buffer="..st.belt.energy)
  assert(spent>0 and spent<=200000,"experimental 200kJ budget lower than native measured consumption")
  log("HYPER_NATIVE_BASELINE assertions passed")
  script.finish_test(true)
 elseif e.tick==200 then error("native machines did not complete") end
end)
