local blackout=true
local function sum(st) return st.source.energy+st.gear.energy+st.belt.energy end
local function obs(label)
 local st=storage.test
 log("HYPER_CHAIN "..label.." tick="..game.tick.." total="..sum(st).." source="..st.source.energy.." gear="..st.gear.energy.." belt="..st.belt.energy.." gear_status="..st.gear.status.." belt_status="..st.belt.status)
end
script.on_init(function()
 local s=game.surfaces.nauvis;s.request_to_generate_chunks({0,0},2);s.force_generate_chunk_requests()
 local pole=assert(s.create_entity{name="medium-electric-pole",position={0,0},force="player"})
 local src=assert(s.create_entity{name="hyper-chain-source",position={-2,0},force="player"})
 local gear=assert(s.create_entity{name="assembling-machine-1",position={0,-4},force="player"})
 local belt=assert(s.create_entity{name="assembling-machine-1",position={4,0},force="player"})
 game.forces.player.recipes["iron-gear-wheel"].enabled=true;game.forces.player.recipes["transport-belt"].enabled=true
 assert(gear.set_recipe("iron-gear-wheel") and belt.set_recipe("transport-belt"))
 src.energy=500000;gear.energy=0;belt.energy=0
 storage.test={pole=pole,source=src,gear=gear,belt=belt,transferred=false};obs("initial")
end)
script.on_event(defines.events.on_tick,function(event)
 local st=storage.test
 if event.tick==60 then st.idle_start=sum(st);obs("idle-start") end
 if event.tick==120 then
  st.idle_end=sum(st);obs("idle-end")
  local gi=st.gear.get_inventory(defines.inventory.crafter_input);local bi=st.belt.get_inventory(defines.inventory.crafter_input)
  assert(gi.insert{name="iron-plate",count=2}==2 and bi.insert{name="iron-plate",count=1}==1)
  st.production_start=sum(st);obs("ingredients-inserted")
 end
 if blackout and event.tick==150 then st.pole.destroy();obs("blackout-start") end
 if blackout and event.tick==210 then
  st.pole=assert(game.surfaces.nauvis.create_entity{name="medium-electric-pole",position={0,0},force="player"});obs("blackout-end")
 end
 if event.tick>=120 and not st.transferred then
  local output=st.gear.get_inventory(defines.inventory.crafter_output)
  if output.get_item_count("iron-gear-wheel")>=1 then
   local input=st.belt.get_inventory(defines.inventory.crafter_input)
   assert(input.insert{name="iron-gear-wheel",count=1}==1,"intermediate insert failed")
   assert(output.remove{name="iron-gear-wheel",count=1}==1,"intermediate remove failed")
   st.transferred=true;obs("gear-transferred")
  end
 end
 if st.transferred and st.belt.get_inventory(defines.inventory.crafter_output).get_item_count("transport-belt")>=2 then
  local elapsed=event.tick-120;local spent=st.production_start-sum(st);local idle=st.idle_start-st.idle_end
  assert(st.gear.get_inventory(defines.inventory.crafter_output).get_item_count("iron-gear-wheel")==0)
  assert(st.gear.get_inventory(defines.inventory.crafter_input).get_item_count("iron-plate")==0)
  assert(st.belt.get_inventory(defines.inventory.crafter_input).get_item_count("iron-plate")==0)
  assert(st.belt.get_inventory(defines.inventory.crafter_input).get_item_count("iron-gear-wheel")==0)
  assert(elapsed == 180, "unexpected chain completion time")
  assert(math.abs(spent - 161422.222222) < 1, "unexpected production energy")
  assert(math.abs(idle - 5000) < 1, "unexpected idle energy")
  obs("complete");log("HYPER_CHAIN result blackout="..tostring(blackout).." ticks="..elapsed.." spent="..spent.." idle60="..idle.." output=2")
  log("HYPER_CHAIN_ASSERTIONS_PASSED");script.finish_test(true)
 elseif event.tick==600 then error("native chain failed to complete") end
end)
