-- Test-only helper appended to Factory Planner's control.lua by tests/run_ingame.py (fp scenarios).
-- It builds a Factory Planner factory from a plain spec, the way a player would in its UI, so the
-- Hyper Factory importer can be tested against Factory Planner's real export.
local FactoryItem = require("backend.data.FactoryItem")
local Line = require("backend.data.Line")
local Module = require("backend.data.Module")
local Beacon = require("backend.data.Beacon")

local function find_grouped(kind, name)
  for _, category in pairs(PROTOTYPE_MAPS[kind]) do
    if type(category) == "table" and category.members and category.members[name] then return category.members[name] end
  end
  -- Ungrouped kinds (beacons) are found directly.
  local ok, direct = pcall(prototyper.util.find, kind, name, nil)
  if ok and direct then return direct end
  error("Factory Planner has no " .. kind .. " " .. name)
end

local function quality(name)
  return assert(prototyper.util.find("qualities", name or "normal", nil), "quality " .. tostring(name))
end

remote.add_interface("hyper-fp-helper", {
  -- spec = { product = item name, amount = per second (or products = {...}), lines = { { recipe, machine, modules = {{name, count}},
  --          beacon = { name, amount, modules = {{name, count}} } } } }
  create = function(player_index, spec)
    local player = game.get_player(player_index)
    -- One product ({product, amount}) or several ({products = {{name, type, amount}}}).
    local products = spec.products or { { name = spec.product, type = "item", amount = spec.amount } }
    local factory
    for _, ps in ipairs(products) do
      local item = assert(prototyper.util.find("items", ps.name, ps.type or "item"), "product " .. ps.name)
      factory = factory or factory_list.add_factory(player, "Hyper import test", nil)
      local product = FactoryItem.init(item, "product")
      product.definition = { type = "amount", amount = ps.amount }
      factory:insert(product)
    end
    for _, ls in ipairs(spec.lines) do
      local recipe = assert(prototyper.util.find("recipes", ls.recipe, nil), "recipe " .. ls.recipe)
      local line = Line.init(recipe)
      factory.top_floor:insert(line)
      local machine = find_grouped("machines", ls.machine)
      assert(line:is_machine_compatible(machine), "Factory Planner: " .. ls.machine .. " cannot make " .. ls.recipe)
      line:change_machine_to_proto(player, machine)
      line.machine:normalize_fuel(player)
      if ls.fuel then
        local category = line.machine.proto.burner and line.machine.proto.burner.combined_category
        local fuel = assert(prototyper.util.find("fuels", ls.fuel, category), "Factory Planner fuel " .. ls.fuel)
        assert(line.machine.fuel, "Factory Planner gave " .. ls.machine .. " no fuel slot")
        line.machine.fuel:set_proto(fuel, player)
      end
      line.machine.module_set:clear()
      for _, m in ipairs(ls.modules or {}) do
        line.machine.module_set:insert(Module.init(find_grouped("modules", m.name), m.count, quality(m.quality)))
      end
      line.machine:summarize_effects()
      if ls.beacon then
        local beacon = Beacon.init(line, find_grouped("beacons", ls.beacon.name))
        beacon.amount = ls.beacon.amount
        beacon.amount_per_machine = ls.beacon.per_machine
        for _, m in ipairs(ls.beacon.modules or {}) do
          beacon.module_set:insert(Module.init(find_grouped("modules", m.name), m.count, quality(m.quality)))
        end
        line:set_beacon(beacon)
      end
    end
    solver.update(player, factory, true)
    return true
  end,
})
