local function state(label, box)
  local inv=box.get_inventory(defines.inventory.chest)
  local parts={}
  for i=1,#inv do
    local s=inv[i]
    if s.valid_for_read then parts[#parts+1]=s.name..":"..s.count..":"..s.spoil_tick end
  end
  log("HYPER_BOUNDARY "..label.." tick="..game.tick.." stacks="..table.concat(parts,","))
end
local function count(box)
 local inv=box.get_inventory(defines.inventory.chest);local n=0
 for i=1,#inv do if inv[i].valid_for_read then n=n+inv[i].count end end
 return n
end
script.on_init(function()
 local s=game.surfaces[1];s.request_to_generate_chunks({0,0},1);s.force_generate_chunk_requests()
 storage.cases={}
 for i,delay in ipairs({1,5}) do
  local src=assert(s.create_entity{name="steel-chest",position={i*8,0},force="player"})
  local held=assert(s.create_entity{name="steel-chest",position={i*8,2},force="player"})
  local out=assert(s.create_entity{name="steel-chest",position={i*8,4},force="player"})
  local source=src.get_inventory(defines.inventory.chest);local target=held.get_inventory(defines.inventory.chest)
  assert(source[1].set_stack{name="yumako-mash",count=10})
  source[1].spoil_tick=game.tick+delay
  local before=source[1].spoil_tick
  assert(target[1].transfer_stack(source[1]),"entry transfer failed")
  assert(not source[1].valid_for_read and target[1].count==10,"entry count mismatch")
  assert(target[1].spoil_tick==before,"entry age changed")
  storage.cases[i]={src=src,held=held,out=out,delay=delay}
  state("entry-"..delay,held)
 end
end)
script.on_event(defines.events.on_tick,function(event)
 for _,case in ipairs(storage.cases) do
  local stack=case.held.get_inventory(defines.inventory.chest)[1]
  if event.tick>0 and event.tick<=5 and stack.valid_for_read and stack.name=="yumako-mash" then
   state("before-freeze-"..case.delay,case.held)
   stack.spoil_tick=stack.spoil_tick+1
  end
  if event.tick>=1 and event.tick<=5 then
   assert(stack.valid_for_read and stack.name=="yumako-mash" and stack.count==10,"held item expired or lost")
   assert(stack.spoil_tick-event.tick==case.delay,"held age changed")
  end
  if event.tick==1 or event.tick==5 then state("held-"..case.delay,case.held) end
  if event.tick==5 then
   local held=case.held.get_inventory(defines.inventory.chest);local out=case.out.get_inventory(defines.inventory.chest)
   assert(held[1].valid_for_read,"held item missing")
   local expected_name,expected_count=held[1].name,held[1].count
   local before=held[1].spoil_tick
   assert(out[1].transfer_stack(held[1]),"exit transfer failed")
   assert(count(case.src)==0 and count(case.held)==0 and count(case.out)==expected_count and expected_count==10,"exit count mismatch")
   assert(out[1].name==expected_name and out[1].spoil_tick==before,"exit changed item or spoil tick")
   state("exit-"..case.delay,case.out)
  elseif event.tick==8 then
   state("after-exit-"..case.delay,case.out)
   local s=case.out.get_inventory(defines.inventory.chest)[1]
   assert(s.valid_for_read and s.count==10,"item lost after exit")
   if case.delay==1 then assert(s.name=="spoilage","expired item did not spoil")
   else assert(s.name=="yumako-mash" and s.spoil_tick==10,"unexpired item changed or gained lifetime") end
  end
 end
 if event.tick==8 then script.finish_test(true) end
end)
