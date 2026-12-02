-- Main building: an electric-energy-interface that only consumes power (the simulated machines' energy).
-- Items enter and leave through script-placed linked containers on its edges (bounded helper entities, ADR-004).

local SIZES = require("scripts.sizes")

-- Art of the small Super Factory building (MIT, see LICENSE-super-factory.txt). Its 8x8 footprint is drawn at
-- scale 0.5 with a shift of (1, -0.5); a factory of `size` tiles shrinks or grows both by size / 8.
local function picture(size)
  local scale = 0.5 * size / 8
  local shift = { 1 * size / 8, -0.5 * size / 8 }
  return {
    layers = {
      { filename = "__hyper-factory__/graphics/factory-shadow.png", width = 768, height = 832,
        scale = scale, shift = shift, draw_as_shadow = true },
      -- Lower layer: the ports sit on the edge tiles and the building's art would otherwise cover those in the
      -- north and west rows.
      { filename = "__hyper-factory__/graphics/factory.png", width = 768, height = 832,
        scale = scale, shift = shift, render_layer = "lower-object-above-shadow" },
    },
  }
end

local function factory(s)
  local half = s.size / 2
  return {
    type = "electric-energy-interface",
    name = s.name,
    icon = "__hyper-factory__/graphics/icons/factory.png",
    icon_size = 64,
    flags = { "placeable-player", "player-creation" },
    minable = { mining_time = 2, result = s.name },
    max_health = 1500,
    corpse = "big-remnants",
    collision_box = { { -half + 0.1, -half + 0.1 }, { half - 0.1, half - 0.1 } },
    selection_box = { { -half, -half }, { half, half } },
    selection_priority = 60,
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
    picture = picture(s.size),
    render_layer = "lower-object-above-shadow",
    open_sound = data.raw["assembling-machine"]["assembling-machine-3"].open_sound,
    close_sound = data.raw["assembling-machine"]["assembling-machine-3"].close_sound,
  }
end
-- Power output: a hidden generator with the building's footprint (so the same poles reach it) that hands the
-- grid the surplus of the factory's own power equipment when the factory exports. Its buffer and flow limit are
-- set by the script each update; it holds only what the grid has not taken yet.
local function power_output(s)
  local half = s.size / 2
  return {
    type = "electric-energy-interface",
    name = s.name .. "-power-output",
    localised_name = { "", { "entity-name." .. s.name }, " (power export)" },
    icon = "__hyper-factory__/graphics/icons/factory.png",
    icon_size = 64,
    hidden = true,
    flags = { "not-blueprintable", "not-deconstructable", "not-on-map", "not-upgradable", "not-flammable", "placeable-off-grid" },
    collision_box = { { -half + 0.1, -half + 0.1 }, { half - 0.1, half - 0.1 } },
    collision_mask = { layers = {} },
    selection_box = { { -0.1, -0.1 }, { 0.1, 0.1 } },
    selectable_in_game = false,
    max_health = 1000,
    energy_source = {
      type = "electric",
      usage_priority = "secondary-output",
      buffer_capacity = "1J",
      input_flow_limit = "0W",
      output_flow_limit = "100GW",
      render_no_network_icon = false,
      render_no_power_icon = false,
    },
    energy_production = "0W",
    energy_usage = "0W",
    gui_mode = "none",
    picture = { filename = "__core__/graphics/empty.png", width = 1, height = 1 },
  }
end
for _, s in ipairs(SIZES) do data:extend({ factory(s), power_output(s) }) end

-- Item port: drawn as a flat plate with an arrow (graphics/ports, made by tools/make_port_sprites.py) instead of a
-- chest. `art` is "<input|output>-<east|south>": inputs are on the west and north edges and outputs on the east and
-- south edges, so each arrow points into (inputs) or out of (outputs) the building.
local function port(name, tint, art)
  local base = data.raw["linked-container"] and data.raw["linked-container"]["linked-chest"]
  local p
  if base then
    p = table.deepcopy(base)
  else
    local chest = data.raw.container["steel-chest"]
    p = { type = "linked-container", picture = table.deepcopy(chest.picture), icons = chest.icons, icon = chest.icon, icon_size = chest.icon_size }
  end
  -- Invisible: the building keeps the original block look; the ports still work (inserters, panel click).
  p.picture = { layers = { { filename = "__core__/graphics/empty.png", width = 1, height = 1 } } }
  p.name = name
  p.type = "linked-container"
  p.hidden = true
  p.minable = nil
  p.inventory_size = 32
  -- Slot filters and the limit bar, like the original's container (the inventory's filter button).
  p.inventory_type = "with_filters_and_bar"
  p.gui_mode = "none"
  -- Inserters must be able to use the ports, so no "no-automated-item-*" flags.
  -- "player-creation" is what lets loaders (vanilla, miniloader ...) unload a port; without it they ignore it.
  p.flags = { "placeable-player", "player-creation", "not-blueprintable", "not-deconstructable", "not-on-map", "not-upgradable", "placeable-off-grid", "not-flammable" }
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
  p.selection_priority = 70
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
  p.selection_priority = 70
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

-- Clicking the building opens it, like a chest: "open-gui" is the game's own click-to-open control. The script
-- (control.lua) opens the factory's input port, which is what shows the panel.
data:extend({
  { type = "custom-input", name = "hyper-factory-open", key_sequence = "", linked_game_control = "open-gui", consuming = "none" },
  { type = "custom-input", name = "hyper-factory-pause", key_sequence = "SHIFT + P", consuming = "none", order = "a" },
  { type = "custom-input", name = "hyper-factory-management", key_sequence = "CONTROL + SHIFT + F", consuming = "none", order = "b" },
})

-- The input is a requester chest: the building keeps fixed slots (one filtered group of slots per item it consumes) and
-- one logistic request section that robots fill (scripts/factory.lua, request_inputs). Same invisible look as the ports.
local REQUEST_SLOTS = 48
local function request_port(name)
  local base = data.raw["logistic-container"] and data.raw["logistic-container"]["requester-chest"]
  if not base then return nil end
  local p = table.deepcopy(base)
  p.name = name
  p.hidden = true
  p.minable = nil
  p.fast_replaceable_group = nil
  p.next_upgrade = nil
  p.logistic_mode = "requester"
  p.max_logistic_slots = REQUEST_SLOTS
  p.inventory_size = REQUEST_SLOTS
  p.inventory_type = "with_filters_and_bar"
  p.use_exact_mode = true
  p.picture = { layers = { { filename = "__core__/graphics/empty.png", width = 1, height = 1 } } }
  p.animation = nil
  p.robot_door = nil   -- the door animation is what drew the blue chest
  p.trash_inventory_size = 0
  p.flags = { "not-blueprintable", "not-deconstructable", "not-on-map", "not-upgradable", "placeable-off-grid", "not-flammable" }
  p.collision_mask = { layers = {} }
  p.selection_priority = 55
  p.max_health = 1000
  p.render_not_in_network_icon = false
  p.icons = { { icon = "__base__/graphics/icons/requester-chest.png", icon_size = 64, tint = { r = 0.4, g = 1, b = 0.4, a = 1 } } }
  p.icon = nil
  return p
end

-- The two item inventories of a building of n tiles (scripts/factory.lua): the input is the building minus its east
-- column, the output is that column. Fluid and heat ports sit above them (higher selection priority).
for _, s in ipairs(SIZES) do
  local n = s.size
  local input = port("hyper-factory-in-" .. n, { r = 0.4, g = 1, b = 0.4, a = 1 })
  local w, hh = (n - 1) / 2, n / 2
  input.localised_name = { "", { "entity-name." .. s.name }, " (input)" }
  input.collision_box = { { -w + 0.15, -hh + 0.15 }, { w - 0.15, hh - 0.15 } }
  input.selection_box = { { -w, -hh }, { w, hh } }
  input.selection_priority = 55
  local output = port("hyper-factory-out-" .. n, { r = 1, g = 0.55, b = 0.3, a = 1 })
  output.localised_name = { "", { "entity-name." .. s.name }, " (output)" }
  output.collision_box = { { -0.35, -hh + 0.15 }, { 0.35, hh - 0.15 } }
  output.selection_box = { { -0.5, -hh }, { 0.5, hh } }
  output.selection_priority = 50
  local request = request_port("hyper-factory-in-req-" .. n)
  if request then
    request.localised_name = input.localised_name
    request.collision_box = input.collision_box
    request.selection_box = input.selection_box
    data:extend({ input, request, output })
  else
    data:extend({ input, output })
  end
end

data:extend({
  heat_port("hyper-factory-heat-input", { r = 1, g = 0.5, b = 0.4, a = 1 }),
  port("hyper-factory-input-port", { r = 0.4, g = 1, b = 0.4, a = 1 }, "input-east"),
  port("hyper-factory-input-port-south", { r = 0.4, g = 1, b = 0.4, a = 1 }, "input-south"),
  port("hyper-factory-output-port", { r = 1, g = 0.55, b = 0.3, a = 1 }, "output-east"),
  port("hyper-factory-output-port-south", { r = 1, g = 0.55, b = 0.3, a = 1 }, "output-south"),
  fluid_port("hyper-factory-fluid-input", { r = 0.4, g = 1, b = 0.4, a = 1 }),
  fluid_port("hyper-factory-fluid-output", { r = 1, g = 0.55, b = 0.3, a = 1 }),
})
