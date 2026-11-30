local base=data.raw["electric-energy-interface"]["electric-energy-interface"]
local function make(name, source)
 local entity=table.deepcopy(base);entity.name=name
 entity.energy_source={type="electric",buffer_capacity=source and "2MJ" or "2756J",usage_priority=source and "secondary-output" or "secondary-input",input_flow_limit=source and "0W" or "1MW",output_flow_limit=source and "1MW" or "0W"}
 entity.energy_production="0W";entity.energy_usage="0W";entity.gui_mode="none";return entity
end
data:extend({make("hyper-timed-source",true),make("hyper-timed-sink",false)})
