local V=require("__hyper-timed-chain__/experiment")
local function inv(e) return e.get_inventory(defines.inventory.crafter_input) end
local function sum_native(st) return st.native_source.energy+st.gear.energy+st.belt.energy end
local function sum_sim(st) return st.sim_source.energy+st.sink.energy end
local function report(label)
 local st=storage.test
 log("HYPER_TIMED "..label.." tick="..game.tick.." native_total="..sum_native(st).." sim_total="..sum_sim(st).." phase="..st.model.phase.." phase_ticks="..st.model.ticks.." native_gear="..st.gear.crafting_progress.." native_belt="..st.belt.crafting_progress.." sink="..st.sink.energy)
end
script.on_init(function()
 local s=game.surfaces.nauvis;s.request_to_generate_chunks({0,0},3);s.force_generate_chunk_requests()
 local function create(name,x,y) return assert(s.create_entity{name=name,position={x,y},force="player"}) end
 local native_pole=create("medium-electric-pole",0,0);local native_source=create("hyper-timed-source",-2,0)
 local gear=create("assembling-machine-1",0,-4);local belt=create("assembling-machine-1",4,0)
 local sim_pole=create("medium-electric-pole",30,0);local sim_source=create("hyper-timed-source",28,0);local sink=create("hyper-timed-sink",32,0);local chest=create("steel-chest",38,0)
 local f=game.forces.player;f.recipes["iron-gear-wheel"].enabled=true;f.recipes["transport-belt"].enabled=true
 assert(gear.set_recipe("iron-gear-wheel") and belt.set_recipe("transport-belt"))
 native_source.energy=500000;sim_source.energy=500000;gear.energy=0;belt.energy=0;sink.energy=0
 local model={sink=sink,chest=chest,phase="idle",ticks=0,paid=0}
 storage.test={native_pole=native_pole,sim_pole=sim_pole,native_source=native_source,sim_source=sim_source,gear=gear,belt=belt,sink=sink,chest=chest,model=model,blackout=script.test_arg=="blackout"}
 report("initial")
end)
script.on_event(defines.events.on_tick,function(e)
 local st=storage.test
 if e.tick>0 then V.tick(st.model) end
 if e.tick==60 then st.idle_native=sum_native(st);st.idle_sim=sum_sim(st);report("idle-start") end
 if e.tick==120 then
  st.start_native=sum_native(st);st.start_sim=sum_sim(st);report("start")
  assert(inv(st.gear).insert{name="iron-plate",count=2}==2 and inv(st.belt).insert{name="iron-plate",count=1}==1)
  assert(st.chest.get_inventory(defines.inventory.chest)[1].set_stack{name="iron-plate",count=3});assert(V.reserve(st.model))
 end
 if st.blackout and e.tick==150 then st.native_pole.destroy();st.sim_pole.destroy();report("blackout-start") end
 if st.blackout and e.tick==210 then
  local s=game.surfaces.nauvis;st.native_pole=assert(s.create_entity{name="medium-electric-pole",position={0,0},force="player"});st.sim_pole=assert(s.create_entity{name="medium-electric-pole",position={30,0},force="player"});report("blackout-end")
 end
 if e.tick>=120 and not st.transferred then
  local out=st.gear.get_inventory(defines.inventory.crafter_output)
  if out.get_item_count("iron-gear-wheel")>0 then assert(inv(st.belt).insert{name="iron-gear-wheel",count=1}==1);assert(out.remove{name="iron-gear-wheel",count=1}==1);st.transferred=true;report("native-gear") end
 end
 if not st.native_done and st.belt.get_inventory(defines.inventory.crafter_output).get_item_count("transport-belt")==2 then st.native_done=e.tick;st.native_spent=st.start_native-sum_native(st);report("native-done") end
 if not st.sim_done and st.model.phase=="done" then st.sim_done=e.tick;st.sim_spent=st.start_sim-sum_sim(st);report("sim-done") end
 if st.sim_done and st.native_done then
  local chest=st.chest.get_inventory(defines.inventory.chest)
  assert(chest.get_item_count("iron-plate")==0 and chest.get_item_count("transport-belt")==2 and not st.model.escrow)
  log("HYPER_TIMED_RESULT blackout="..tostring(st.blackout).." native_tick="..st.native_done.." sim_tick="..st.sim_done.." native_j="..st.native_spent.." sim_j="..st.sim_spent.." idle_native="..(st.idle_native-st.start_native).." idle_sim="..(st.idle_sim-st.start_sim))
  log("HYPER_TIMED_ASSERTIONS_PASSED");script.finish_test(true)
 elseif e.tick==600 then error("timed chain failed to complete") end
end)
