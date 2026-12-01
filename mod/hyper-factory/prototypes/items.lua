-- Icon of the small Super Factory building (MIT, see LICENSE-super-factory.txt).
local ICON = { { icon = "__hyper-factory__/graphics/icons/factory.png", icon_size = 64 } }

local function exists(kind, name) return data.raw[kind] and data.raw[kind][name] ~= nil end

-- Building cost, one chest each, 10 s, no research: the small building costs a wooden chest as in Super Factory;
-- the medium and large ones take an iron and a steel chest (our choice, not balanced yet). Falls back to plates
-- if a mod set removes the chest.
local SIZES = require("scripts.sizes")
for i, s in ipairs(SIZES) do
  local ingredients = { { type = "item", name = "iron-plate", amount = 8 * i } }
  if exists("item", s.chest) then ingredients = { { type = "item", name = s.chest, amount = 1 } } end
  data:extend({
    {
      -- Item-with-tags only so packed factories from saves before 0.8 (they carry a plan in their tags) still work.
      type = i == 1 and "item-with-tags" or "item",
      name = s.name,
      icons = ICON,
      subgroup = "production-machine",
      order = "z[hyper-factory]-" .. i,
      place_result = s.name,
      stack_size = 10,
    },
    {
      type = "recipe",
      name = s.name,
      enabled = true, -- no research needed
      energy_required = 10,
      ingredients = ingredients,
      results = { { type = "item", name = s.name, amount = 1 } },
    },
  })
end

data:extend({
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
      entity_type_filters = { "assembling-machine", "furnace", "mining-drill", "beacon", "solar-panel", "accumulator", "boiler", "generator", "burner-generator", "electric-energy-interface" },
    },
    alt_select = {
      border_color = { r = 1, g = 0.8, b = 0.3 },
      cursor_box_type = "entity",
      mode = { "same-force", "any-entity" },
      entity_type_filters = { "assembling-machine", "furnace", "mining-drill", "beacon", "solar-panel", "accumulator", "boiler", "generator", "burner-generator", "electric-energy-interface" },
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
