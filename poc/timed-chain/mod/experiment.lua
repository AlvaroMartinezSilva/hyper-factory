-- Isolated fixed-recipe experiment. No production lifecycle or save support.
local V={}
local work_energy=4000/3
local idle_energy=250/3
function V.reserve(state)
 local source=state.chest.get_inventory(defines.inventory.chest)
 if state.phase~="idle" then return false,"busy" end
 local stack=source[1]
 if not stack.valid_for_read or stack.name~="iron-plate" or stack.quality.name~="normal" or stack.count~=3 then return false,"input" end
 local escrow=game.create_inventory(1)
 if not escrow[1].swap_stack(stack) then escrow.destroy();return false,"reservation" end
 state.escrow=escrow;state.phase="gear";state.ticks=0
 return true,"reserved"
end
function V.tick(state)
 local sink=state.sink
 if state.phase=="done" then return end
 local cost=state.phase=="idle" and idle_energy or work_energy
 if sink.energy+1e-8<cost then return end
 if state.phase=="belt" and state.ticks==59 then
  local dest=state.chest.get_inventory(defines.inventory.chest)
  if dest.get_insertable_count{name="transport-belt",quality="normal"}<2 then return end
  local n=dest.insert{name="transport-belt",quality="normal",count=2}
  if n~=2 then if n>0 then assert(dest.remove{name="transport-belt",quality="normal",count=n}==n) end;return end
  if state.escrow.remove{name="iron-plate",quality="normal",count=3}~=3 then
   assert(dest.remove{name="transport-belt",quality="normal",count=2}==2);error("escrow invariant broken")
  end
  state.escrow.destroy();state.escrow=nil;state.phase="done"
  sink.energy=sink.energy-cost;state.paid=state.paid+cost;return
 end
 sink.energy=sink.energy-cost;state.paid=state.paid+cost
 if state.phase=="gear" or state.phase=="belt" then
  state.ticks=state.ticks+1
  if state.phase=="gear" and state.ticks==60 then state.phase="belt";state.ticks=0 end
 end
end
return V
