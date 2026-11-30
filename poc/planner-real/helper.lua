local FactoryItem = require("backend.data.FactoryItem")
local Line = require("backend.data.Line")
remote.add_interface("hyper-fixture-helper", {
  create = function(index)
    local player=game.get_player(index)
    local item=assert(prototyper.util.find("items","iron-gear-wheel","item"), "item prototype missing")
    local recipe=assert(prototyper.util.find("recipes","iron-gear-wheel",nil), "recipe prototype missing")
    local factory=factory_list.add_factory(player,"Hyper test gears",item)
    local product=FactoryItem.init(item,"product")
    product.definition={type="amount",amount=60}
    factory:insert(product)
    local line=Line.init(recipe)
    assert(line:change_machine_to_default(player),"machine selection failed")
    factory.top_floor:insert(line)
    line.recipe:apply_temperature_defaults(player,item)
    line.machine:reset(player)
    line:setup_beacon(player)
    solver.update(player,factory,true)
    return true
  end
})
