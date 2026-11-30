-- Scenario-only experiment. Never attach this incomplete lifecycle to a real save.
local V={}
local function count(inv,name) return inv.get_item_count{name=name,quality="normal"} end
function V.bind(state)
 local inv=state.chest.get_inventory(defines.inventory.chest)
 if state.escrow then return false end
 if count(inv,"assembling-machine-1")<2 then return false end
 local escrow=game.create_inventory(1)
 local removed=inv.remove{name="assembling-machine-1",quality="normal",count=2}
 assert(removed==2,"equipment reservation changed unexpectedly")
 assert(escrow.insert{name="assembling-machine-1",quality="normal",count=2}==2,"equipment escrow failed")
 state.escrow=escrow
 return true
end
-- Atomic in a synchronous test event on a native chest; reject insufficient space.
-- A fixed experimental energy charge, not a native equivalent or universal bound.
function V.step(state)
 local inv=state.chest.get_inventory(defines.inventory.chest)
 if not state.escrow or count(state.escrow,"assembling-machine-1")~=2 then return false,"equipment" end
 if state.sink.energy<200000 then return false,"power" end
 if count(inv,"iron-plate")<3 then return false,"input" end
 if inv.get_insertable_count{name="transport-belt",quality="normal"}<2 then return false,"output" end
 local inserted=inv.insert{name="transport-belt",quality="normal",count=2}
 if inserted~=2 then
   if inserted>0 then assert(inv.remove{name="transport-belt",quality="normal",count=inserted}==inserted) end
   return false,"output-race"
 end
 local removed=inv.remove{name="iron-plate",quality="normal",count=3}
 if removed~=3 then
   assert(inv.remove{name="transport-belt",quality="normal",count=2}==2)
   if removed>0 then assert(inv.insert{name="iron-plate",quality="normal",count=removed}==removed) end
   return false,"input-race"
 end
 state.sink.energy=state.sink.energy-200000
 return true,"complete"
end
return V
