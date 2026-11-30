-- Scenario-only escrow for exactly one stack of two normal assembler-1 items.
-- Never connect to a real world until lifecycle, save/load, crashes and recovery are proven.
local E={}
local function valid(inv) return inv~=nil and inv.valid end
local function valid_stack(s)
 return s and s.valid_for_read and s.name=="assembling-machine-1" and s.quality.name=="normal" and s.count==2
end
function E.reserve(source,slot)
 if not valid(source) or type(slot)~="number" or slot~=math.floor(slot) or slot<1 or slot>#source then return nil,"source" end
 local original=source[slot]
 if not valid_stack(original) then return nil,"equipment" end
 local buffer=game.create_inventory(1)
 if not buffer[1].swap_stack(original) then buffer.destroy();return nil,"swap-failed" end
 return {inventory=buffer},"reserved"
end
-- Release succeeds only by swapping the complete stack into an empty usable slot.
-- A full or invalid destination keeps the escrow inventory intact for retry.
function E.release(state,destination)
 if type(state)~="table" or not valid(state.inventory) then return false,"no-escrow" end
 if not valid_stack(state.inventory[1]) then return false,"invalid-escrow" end
 if not valid(destination) or destination==state.inventory then return false,"destination" end
 local slot,index=destination.find_empty_stack{name="assembling-machine-1",quality="normal"}
 if not slot then return false,"full" end
 if destination.supports_bar() and index>=destination.get_bar() then return false,"full" end
 if not slot.swap_stack(state.inventory[1]) then return false,"swap-failed" end
 state.inventory.destroy();state.inventory=nil
 return true,"released"
end
return E
