local E=require("__hyper-escrow-save-poc__/escrow")
local function count(inv) if not inv or not inv.valid then return 0 end return inv.get_item_count{name="assembling-machine-1",quality="normal"} end
local function setup()
 local s=game.surfaces.nauvis;s.request_to_generate_chunks({0,0},2);s.force_generate_chunk_requests()
 local a=assert(s.create_entity{name="steel-chest",position={0,0},force="player"})
 local b=assert(s.create_entity{name="steel-chest",position={5,0},force="player"})
 local source=a.get_inventory(defines.inventory.chest);local dest=b.get_inventory(defines.inventory.chest)
 assert(source[1].set_stack{name="assembling-machine-1",quality="normal",count=2})
 local escrow=assert(E.reserve(source,1))
 assert(count(source)==0 and count(escrow.inventory)==2)
 assert(dest[1].set_stack{name="iron-plate",count=1});dest.set_bar(2)
 storage.fixture={source=a,destination=b,escrow=escrow}
 log("HYPER_ESCROW_SAVE setup source=0 escrow=2 destination=0")
 game.server_save("hyper-escrow-save")
end
local function verify()
 local st=assert(storage.fixture,"fixture missing from storage")
 assert(st.source.valid and st.destination.valid,"entities did not persist")
 local source=st.source.get_inventory(defines.inventory.chest);local dest=st.destination.get_inventory(defines.inventory.chest)
 assert(count(source)==0 and count(st.escrow.inventory)==2 and count(dest)==0,"deposit did not persist")
 local ok,reason=E.release(st.escrow,dest)
 assert(not ok and reason=="full" and count(st.escrow.inventory)==2,"blocked return lost deposit")
 log("HYPER_ESCROW_SAVE blocked escrow=2 destination=0")
 dest.set_bar();ok,reason=E.release(st.escrow,dest)
 assert(ok and reason=="released" and count(dest)==2 and st.escrow.inventory==nil,"return incorrect")
 ok,reason=E.release(st.escrow,dest)
 assert(not ok and reason=="no-escrow" and count(dest)==2 and count(source)==0,"repeat return duplicated or lost machines")
 log("HYPER_ESCROW_SAVE assertions passed loaded=2 blocked=2 released=2 duplicate=0")
end
script.on_event(defines.events.on_tick,function(event)
 if script.test_arg=="verify" then
  local ok,err=pcall(verify)
  if not ok then log("HYPER_ESCROW_SAVE ERROR "..tostring(err)) end
  script.finish_test(ok)
 elseif not script.test_arg and event.tick==2 then
  setup()
 end
end)
