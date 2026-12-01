-- Test-only power source with a large buffer that the scenario refills.
local source = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
source.name = "hyper-test-source"
source.energy_source = { type = "electric", buffer_capacity = "1GJ", usage_priority = "primary-output", input_flow_limit = "0W", output_flow_limit = "1GW" }
source.energy_production = "0W"
source.energy_usage = "0W"
source.gui_mode = "none"
data:extend({ source })

-- Test-only consumer that always wants a lot of power (so generators have demand to meet).
local sink = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
sink.name = "hyper-test-sink"
sink.energy_source = { type = "electric", buffer_capacity = "10MJ", usage_priority = "secondary-input", input_flow_limit = "1GW", output_flow_limit = "0W" }
sink.energy_production = "0W"
sink.energy_usage = "500MW"
sink.gui_mode = "none"
data:extend({ sink })

-- Test-only fixed generator, the same definition as KS Power's wind turbine (an electric energy interface that makes
-- 15 kW, uses nothing and takes nothing from the grid; no script drives it).
local wind = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
wind.name = "hyper-test-wind"
wind.minable = { mining_time = 0.5, result = "hyper-test-wind" }
wind.energy_source = { type = "electric", buffer_capacity = "15kJ", usage_priority = "primary-output", input_flow_limit = "0kW", output_flow_limit = "30kW" }
wind.energy_production = "15kW"
wind.energy_usage = "0kW"
wind.gui_mode = "none"
wind.hidden = false
data:extend({ wind, { type = "item", name = "hyper-test-wind", icon = "__base__/graphics/icons/accumulator.png", icon_size = 64,
  subgroup = "energy", order = "z", place_result = "hyper-test-wind", stack_size = 20 } })
