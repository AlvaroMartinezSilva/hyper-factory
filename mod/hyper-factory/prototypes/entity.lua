-- Main building: an electric-energy-interface that only consumes power (the simulated machines' energy).
-- Items enter and leave through script-placed linked containers on its edges (bounded helper entities, ADR-004).

local SIZE = 5
local SCALE = SIZE / 3
local TINT = { r = 0.55, g = 0.8, b = 1, a = 1 }

local function scaled_animation()
  local am3 = data.raw["assembling-machine"]["assembling-machine-3"]
  local anim = table.deepcopy(am3.graphics_set and am3.graphics_set.animation or am3.animation)
  local function fix(layer)
    layer.scale = (layer.scale or 1) * SCALE
    if not layer.draw_as_shadow then layer.tint = TINT end
    if layer.shift then layer.shift = { layer.shift[1] * SCALE, layer.shift[2] * SCALE } end
  end
  if anim.layers then for _, l in pairs(anim.layers) do fix(l) end else fix(anim) end
  return anim
end

local half = SIZE / 2
local factory = {
  type = "electric-energy-interface",
  name = "hyper-factory",
  icons = { { icon = "__base__/graphics/icons/assembling-machine-3.png", icon_size = 64, tint = TINT } },
  flags = { "placeable-player", "player-creation" },
  minable = { mining_time = 2, result = "hyper-factory" },
  max_health = 1500,
  corpse = "big-remnants",
  collision_box = { { -half + 0.1, -half + 0.1 }, { half - 0.1, half - 0.1 } },
  selection_box = { { -half, -half }, { half, half } },
  selection_priority = 40,
  energy_source = {
    type = "electric",
    usage_priority = "secondary-input",
    buffer_capacity = "10MJ",
    input_flow_limit = "100GW",
    output_flow_limit = "0W",
  },
  energy_production = "0W",
  energy_usage = "0W",
  gui_mode = "none",
  animation = scaled_animation(),
  open_sound = data.raw["assembling-machine"]["assembling-machine-3"].open_sound,
  close_sound = data.raw["assembling-machine"]["assembling-machine-3"].close_sound,
}

local function port(name, tint)
  local base = data.raw["linked-container"] and data.raw["linked-container"]["linked-chest"]
  local p
  if base then
    p = table.deepcopy(base)
  else
    local chest = data.raw.container["steel-chest"]
    p = { type = "linked-container", picture = table.deepcopy(chest.picture), icons = chest.icons, icon = chest.icon, icon_size = chest.icon_size }
  end
  p.name = name
  p.type = "linked-container"
  p.hidden = true
  p.minable = nil
  p.inventory_size = 32
  p.inventory_type = "normal"
  p.gui_mode = "none"
  -- Inserters must be able to use the ports, so no "no-automated-item-*" flags.
  p.flags = { "not-blueprintable", "not-deconstructable", "not-on-map", "not-upgradable", "placeable-off-grid", "not-flammable" }
  p.collision_box = { { -0.35, -0.35 }, { 0.35, 0.35 } }
  p.collision_mask = { layers = {} }
  p.selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } }
  p.selection_priority = 60
  p.max_health = 1000
  p.icons = { { icon = "__base__/graphics/icons/linked-chest-icon.png", icon_size = 64, tint = tint } }
  p.icon = nil
  -- Circuit wires: like a chest, a port sends its contents (shared by all ports on that side) as signals.
  local steel = data.raw.container["steel-chest"]
  p.circuit_wire_max_distance = steel.circuit_wire_max_distance or 9
  p.circuit_connector = p.circuit_connector or table.deepcopy(steel.circuit_connector)
  p.draw_circuit_wires = true
  if p.picture and p.picture.layers then
    for _, l in pairs(p.picture.layers) do if not l.draw_as_shadow then l.tint = tint end end
  end
  return p
end

-- Fluid port: a pipe stub on one edge tile with a single outward connection (the entity direction picks
-- the side). The script adds and removes fluid through the port's fluid segment, so the whole connected
-- pipe network is the buffer. One fluid per port; the script sets a fluid filter when the API allows it.
local function fluid_port(name, tint)
  local p = table.deepcopy(data.raw["pipe-to-ground"]["pipe-to-ground"])
  p.name = name
  p.hidden = true
  p.minable = nil
  p.fast_replaceable_group = nil
  p.next_upgrade = nil
  p.flags = { "not-blueprintable", "not-deconstructable", "not-on-map", "not-upgradable", "not-flammable", "placeable-off-grid" }
  p.collision_box = { { -0.35, -0.35 }, { 0.35, 0.35 } }
  p.collision_mask = { layers = {} }
  p.selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } }
  p.selection_priority = 60
  p.max_health = 1000
  p.fluid_box = {
    volume = 1000,
    pipe_covers = p.fluid_box and p.fluid_box.pipe_covers,
    pipe_connections = { { direction = defines.direction.north, position = { 0, 0 } } },
  }
  p.icons = { { icon = "__base__/graphics/icons/pipe-to-ground.png", icon_size = 64, tint = tint } }
  p.icon = nil
  if p.pictures then
    for _, pic in pairs(p.pictures) do
      local layers = pic.layers or { pic }
      for _, l in pairs(layers) do if not l.draw_as_shadow then l.tint = tint end end
    end
  end
  return p
end

-- Heat port: a heat interface on one edge tile that heat pipes connect to. The script takes the heat the
-- simulated heat machines use (Py turns the electric furnace into one) by lowering its temperature.
-- Specific heat and max temperature must match HEAT_SPECIFIC_HEAT and the clamp in scripts/factory.lua.
local function heat_port(name, tint)
  local base = data.raw["heat-interface"] and data.raw["heat-interface"]["heat-interface"]
  local p = table.deepcopy(base)
  p.name = name
  p.hidden = true
  p.minable = nil
  p.gui_mode = "none"
  p.flags = { "not-blueprintable", "not-deconstructable", "not-on-map", "not-upgradable", "not-flammable", "placeable-off-grid" }
  p.collision_box = { { -0.35, -0.35 }, { 0.35, 0.35 } }
  p.collision_mask = { layers = {} }
  p.selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } }
  p.selection_priority = 60
  p.max_health = 1000
  p.heat_buffer = {
    max_temperature = 5000,
    specific_heat = "10MJ",
    max_transfer = "100GW",
    default_temperature = 15,
    min_working_temperature = 15,
    connections = {
      { position = { 0, 0 }, direction = defines.direction.north },
      { position = { 0, 0 }, direction = defines.direction.east },
      { position = { 0, 0 }, direction = defines.direction.south },
      { position = { 0, 0 }, direction = defines.direction.west },
    },
  }
  p.icons = { { icon = "__base__/graphics/icons/heat-interface.png", icon_size = 64, tint = tint } }
  p.icon = nil
  return p
end

data:extend({
  heat_port("hyper-factory-heat-input", { r = 1, g = 0.5, b = 0.4, a = 1 }),
  factory,
  port("hyper-factory-input-port", { r = 0.4, g = 1, b = 0.4, a = 1 }),
  port("hyper-factory-output-port", { r = 1, g = 0.55, b = 0.3, a = 1 }),
  fluid_port("hyper-factory-fluid-input", { r = 0.4, g = 1, b = 0.4, a = 1 }),
  fluid_port("hyper-factory-fluid-output", { r = 1, g = 0.55, b = 0.3, a = 1 }),
})
