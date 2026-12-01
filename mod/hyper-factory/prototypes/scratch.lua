-- Factory Planner import: plan lines are built for a moment on a hidden surface so their real speed,
-- productivity and energy can be read from live machines (ADR-006). These hidden helpers power them.

local TINT = { r = 0.55, g = 0.8, b = 1, a = 1 }

local pole = table.deepcopy(data.raw["electric-pole"]["substation"])
pole.name = "hyper-factory-scratch-pole"
pole.hidden = true
pole.minable = nil
pole.next_upgrade = nil
pole.fast_replaceable_group = nil
pole.flags = { "not-blueprintable", "not-deconstructable", "not-on-map", "placeable-off-grid" }
pole.collision_mask = { layers = {} }
pole.supply_area_distance = 64
pole.maximum_wire_distance = 64

local power = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
power.name = "hyper-factory-scratch-power"
power.hidden = true
power.minable = nil
power.flags = { "not-blueprintable", "not-deconstructable", "not-on-map", "placeable-off-grid" }
power.collision_mask = { layers = {} }
power.energy_source = {
  type = "electric",
  usage_priority = "primary-output",
  buffer_capacity = "100GJ",
  input_flow_limit = "0W",
  output_flow_limit = "100GW",
}
power.energy_production = "100GW"
power.energy_usage = "0W"
power.gui_mode = "none"

data:extend({
  pole,
  power,
  {
    type = "shortcut",
    name = "hyper-factory-import-fp",
    action = "lua",
    technology_to_unlock = "hyper-factory",
    unavailable_until_unlocked = true,
    icons = { { icon = "__base__/graphics/icons/assembling-machine-3.png", icon_size = 64, tint = { r = 1, g = 0.8, b = 0.4, a = 1 } } },
    small_icons = { { icon = "__base__/graphics/icons/assembling-machine-3.png", icon_size = 64, tint = { r = 1, g = 0.8, b = 0.4, a = 1 } } },
  },
})
