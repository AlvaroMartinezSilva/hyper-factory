local function get(box) return box.get_inventory(defines.inventory.chest)[1] end
local function inspect(case,label)
 local a,b,c=get(case.src),get(case.hold),get(case.out)
 local x,y=case.inserter_in.held_stack,case.inserter_out.held_stack
 local stacks={source=a,input_hand=x,holding=b,output_hand=y,exit=c}
 local total=0;local locations={}
 for name,stack in pairs(stacks) do
  if stack.valid_for_read then total=total+stack.count;locations[#locations+1]=name..":"..stack.name..":"..stack.count..":"..stack.spoil_tick end
 end
 table.sort(locations)
 assert(total==1,"item count across chests and inserters changed: "..total)
 local view=table.concat(locations,",")
 if view~=case.previous then log("HYPER_INSERTER "..label.." tick="..game.tick.." "..view);case.previous=view end
end
script.on_init(function()
 local s=game.surfaces[1];s.request_to_generate_chunks({0,0},2);s.force_generate_chunk_requests();storage.cases={}
 for i,deadline in ipairs({10,500}) do
  local y=i*12
  local function put(name,x)
   return assert(s.create_entity{name=name,position={x,y},direction=defines.direction.west,force="player"})
  end
  local case={src=put("steel-chest",0),inserter_in=put("fast-inserter",1),hold=put("steel-chest",2),inserter_out=put("fast-inserter",3),out=put("steel-chest",4),deadline=deadline}
  local stack=get(case.src);assert(stack.set_stack{name="yumako-mash",count=1});stack.spoil_tick=deadline
  storage.cases[i]=case;inspect(case,"case-"..deadline)
 end
end)
script.on_event(defines.events.on_tick,function(event)
 for _,case in ipairs(storage.cases) do
  case.inserter_in.energy=500000;case.inserter_out.energy=500000
  local stack=get(case.hold)
  if event.tick>0 and stack.valid_for_read and stack.name=="yumako-mash" then
   stack.spoil_tick=stack.spoil_tick+1
  end
  inspect(case,"case-"..case.deadline)
  if event.tick==1 or event.tick==60 then
   local x=case.inserter_in;local a,b=x.pickup_position,x.drop_position
   log("HYPER_INSERTER DEBUG "..case.deadline.." tick="..event.tick.." status="..x.status.." energy="..x.energy.." pickup="..a.x..","..a.y.." drop="..b.x..","..b.y)
  end
 end
 if event.tick==30 then
  local expired=get(storage.cases[1].out);local fresh=get(storage.cases[2].out)
  assert(expired.valid_for_read and expired.name=="spoilage" and expired.count==1,"near-expiry hand result differs")
  assert(fresh.valid_for_read and fresh.name=="yumako-mash" and fresh.count==1 and fresh.spoil_tick==501,"frozen duration or transfer age differs")
 end
 if event.tick==240 then script.finish_test(true) end
end)
