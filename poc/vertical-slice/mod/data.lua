local chest=table.deepcopy(data.raw.container["steel-chest"])
chest.name="hyper-vertical-chest";chest.minable=nil
local original=data.raw["electric-energy-interface"]["electric-energy-interface"]
local function power(name, priority)
 local entity=table.deepcopy(original);entity.name=name
 entity.energy_source={type="electric",buffer_capacity="300kJ",usage_priority=priority,input_flow_limit=priority=="secondary-input" and "1MW" or "0W",output_flow_limit=priority=="secondary-output" and "1MW" or "0W"}
 entity.energy_production="0W";entity.energy_usage="0W";entity.gui_mode="none"
 return entity
end
data:extend({chest,power("hyper-vertical-sink","secondary-input"),power("hyper-vertical-source","secondary-output")})
