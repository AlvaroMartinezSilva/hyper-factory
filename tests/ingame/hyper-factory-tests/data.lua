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
