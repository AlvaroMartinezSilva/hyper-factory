local entity=table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
entity.name="hyper-chain-source"
entity.energy_source={type="electric",buffer_capacity="2MJ",usage_priority="secondary-output",output_flow_limit="1MW",input_flow_limit="0W"}
entity.energy_production="0W";entity.energy_usage="0W";entity.gui_mode="none"
data:extend({entity})
