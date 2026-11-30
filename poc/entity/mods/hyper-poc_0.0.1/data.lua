local entity = table.deepcopy(data.raw.container["steel-chest"])
entity.name = "hyper-poc-container"
entity.minable = {mining_time = 0.1, result = "hyper-poc-container"}
local item = table.deepcopy(data.raw.item["steel-chest"])
item.name = "hyper-poc-container"
item.place_result = "hyper-poc-container"
data:extend{entity, item, {type="item", name="hyper-poc-perishable", icon="__base__/graphics/icons/iron-plate.png", stack_size=100, spoil_ticks=120, spoil_result="iron-plate"}}
