local base = data.raw["electric-energy-interface"]["electric-energy-interface"]
local function make(name, priority)
  local entity = table.deepcopy(base)
  entity.name = name
  entity.energy_source = {type = "electric", buffer_capacity = "60kJ", usage_priority = priority, input_flow_limit = "60kW", output_flow_limit = "60kW"}
  entity.energy_production = "0W"
  entity.energy_usage = "0W"
  entity.gui_mode = "none"
  return entity
end
data:extend({make("hyper-poc-source", "secondary-output"), make("hyper-poc-sink", "secondary-input")})
