local FactoryItem=require("backend.data.FactoryItem")
local Line=require("backend.data.Line")
local Module=require("backend.data.Module")
local function find_grouped(kind, name)
  for _,category in pairs(PROTOTYPE_MAPS[kind]) do
    if type(category)=="table" and category.members and category.members[name] then return category.members[name] end
  end
  error("not found " .. kind .. ":" .. name)
end
remote.add_interface("hyper-fp-py-helper",{
  create=function(index)
    local player=game.get_player(index); player.force.research_all_technologies()
    local item=assert(prototyper.util.find("items","numal-mk02","item"),"target missing")
    local recipe=assert(prototyper.util.find("recipes","numal-mk02",nil),"recipe missing")
    local factory=factory_list.add_factory(player,"Hyper Py numal fixture",item)
    local product=FactoryItem.init(item,"product"); product.definition={type="amount",amount=1}; factory:insert(product)
    local line=Line.init(recipe); factory.top_floor:insert(line)
    local machine=find_grouped("machines","rc-mk01")
    assert(line:is_machine_compatible(machine),"FP machine incompatible with recipe")
    line:change_machine_to_proto(player,machine)
    line.machine:reset(player)
    local module=find_grouped("modules","numal")
    local quality=assert(prototyper.util.find("qualities","normal",nil))
    line.machine.module_set:insert(Module.init(module,1,quality))
    line.machine:summarize_effects()
    solver.update(player,factory,true)
    return true
  end
})
