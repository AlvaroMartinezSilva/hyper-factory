-- Test-only power source with a large buffer that the scenario refills.
local source = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
source.name = "hyper-test-source"
source.energy_source = { type = "electric", buffer_capacity = "1GJ", usage_priority = "primary-output", input_flow_limit = "0W", output_flow_limit = "1GW" }
source.energy_production = "0W"
source.energy_usage = "0W"
source.gui_mode = "none"
data:extend({ source })
