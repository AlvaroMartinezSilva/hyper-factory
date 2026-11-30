local TINT = { r = 0.55, g = 0.8, b = 1, a = 1 }
local ICON = { { icon = "__base__/graphics/icons/assembling-machine-3.png", icon_size = 64, tint = TINT } }

local function exists(kind, name) return data.raw[kind] and data.raw[kind][name] ~= nil end

-- Frame cost: only ingredients that exist in this mod set (Pyanodons removes or renames some).
local ingredients = {}
local function want(name, amount)
  if exists("item", name) then ingredients[#ingredients + 1] = { type = "item", name = name, amount = amount } end
end
want("steel-plate", 20)
want("electronic-circuit", 10)
want("iron-gear-wheel", 20)
if #ingredients == 0 then ingredients = { { type = "item", name = "iron-plate", amount = 50 } } end

local science = { { "automation-science-pack", 1 } }
if exists("tool", "logistic-science-pack") then science[#science + 1] = { "logistic-science-pack", 1 } end
local prerequisites = {}
for _, t in ipairs({ "automation-2", "electronics" }) do
  if exists("technology", t) then prerequisites[#prerequisites + 1] = t; break end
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
    enabled = false,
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
      entity_type_filters = { "assembling-machine", "furnace", "beacon" },
    },
    alt_select = {
      border_color = { r = 1, g = 0.8, b = 0.3 },
      cursor_box_type = "entity",
      mode = { "same-force", "any-entity" },
      entity_type_filters = { "assembling-machine", "furnace", "beacon" },
    },
  },
  {
    type = "shortcut",
    name = "hyper-factory-compressor",
    action = "spawn-item",
    item_to_spawn = "hyper-factory-compressor",
    technology_to_unlock = "hyper-factory",
    unavailable_until_unlocked = true,
    icon = "__base__/graphics/icons/assembling-machine-3.png",
    icon_size = 64,
    small_icon = "__base__/graphics/icons/assembling-machine-3.png",
    small_icon_size = 64,
  },
  {
    type = "technology",
    name = "hyper-factory",
    icons = { { icon = "__base__/graphics/technology/automation-2.png", icon_size = 256, tint = TINT } },
    prerequisites = prerequisites,
    effects = { { type = "unlock-recipe", recipe = "hyper-factory" } },
    unit = { count = 100, ingredients = science, time = 30 },
  },
})
