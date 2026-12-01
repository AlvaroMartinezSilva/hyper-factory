-- Icon of the small Super Factory building (MIT, see LICENSE-super-factory.txt).
local ICON = { { icon = "__hyper-factory__/graphics/icons/factory.png", icon_size = 64 } }

local function exists(kind, name) return data.raw[kind] and data.raw[kind][name] ~= nil end

-- Frame cost, as in Super Factory's small building: one wooden chest, 10 s, no research. Fall back to an
-- iron chest or plates if a mod set removes it.
local ingredients = { { type = "item", name = "iron-plate", amount = 8 } }
for _, name in ipairs({ "wooden-chest", "iron-chest" }) do
  if exists("item", name) then ingredients = { { type = "item", name = name, amount = 1 } } break end
end

data:extend({
  {
    -- Item-with-tags: a configured factory carries its compiled plan and simulation state in its tags.
    type = "item-with-tags",
    name = "hyper-factory",
    icons = ICON,
    subgroup = "production-machine",
    order = "z[hyper-factory]",
    place_result = "hyper-factory",
    stack_size = 1,
  },
  {
    type = "recipe",
    name = "hyper-factory",
    enabled = true, -- no research needed
    energy_required = 10,
    ingredients = ingredients,
    results = { { type = "item", name = "hyper-factory", amount = 1 } },
  },
  {
    type = "selection-tool",
    name = "hyper-factory-compressor",
    icons = ICON,
    flags = { "only-in-cursor", "not-stackable", "spawnable" },
    hidden = true,
    stack_size = 1,
    select = {
      border_color = { r = 0.3, g = 0.8, b = 1 },
      cursor_box_type = "entity",
      mode = { "same-force", "any-entity" },
      entity_type_filters = { "assembling-machine", "furnace", "mining-drill", "beacon", "solar-panel", "accumulator", "boiler", "generator", "burner-generator" },
    },
    alt_select = {
      border_color = { r = 1, g = 0.8, b = 0.3 },
      cursor_box_type = "entity",
      mode = { "same-force", "any-entity" },
      entity_type_filters = { "assembling-machine", "furnace", "mining-drill", "beacon", "solar-panel", "accumulator", "boiler", "generator", "burner-generator" },
    },
  },
  {
    type = "shortcut",
    name = "hyper-factory-compressor",
    action = "spawn-item",
    item_to_spawn = "hyper-factory-compressor",
    icon ="__base__/graphics/icons/assembling-machine-3.png",
    icon_size = 64,
    small_icon = "__base__/graphics/icons/assembling-machine-3.png",
    small_icon_size = 64,
  },
})
