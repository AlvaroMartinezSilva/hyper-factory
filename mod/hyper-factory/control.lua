local C = require("scripts.compiler")
local F = require("scripts.factory")
local G = require("scripts.gui")

script.on_init(function()
  F.init_storage()
  F.rebuild_buckets()
end)

script.on_configuration_changed(function()
  F.init_storage()
  -- Prototypes or mods may have changed: re-validate every plan against the current game (fail closed).
  F.recompile_all()
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting and event.setting:find("^hyper%-factory%-") then F.recompile_all() end
end)

script.on_event(defines.events.on_tick, function(event) F.on_tick(event.tick) end)
script.on_event(defines.events.on_research_finished, function(event) F.recompile_force(event.research.force) end)

---------------------------------------------------------------------------------------------------
-- Building and removing

-- A packed factory item (plan + escrow) wins over blueprint tags (plan only), so its machines are never lost.
local function tags_from(event)
  local stack = event.stack
  if stack and stack.valid_for_read and stack.is_item_with_tags and stack.tags and stack.tags.plan then return stack.tags end
  local consumed = event.consumed_items
  if consumed and consumed.valid then
    for i = 1, #consumed do
      local s = consumed[i]
      if s.valid_for_read and s.name == "hyper-factory" and s.tags and s.tags.plan then return s.tags end
    end
  end
  if event.tags and event.tags.plan then return event.tags end
  return nil
end

-- Blueprints carry the plan and the list of machines it needs, never the machines themselves.
script.on_event(defines.events.on_player_setup_blueprint, function(event)
  local player = game.get_player(event.player_index)
  local candidates = { event.stack, player.blueprint_to_setup, player.cursor_stack }
  local bp
  for _, s in pairs(candidates) do
    if s and s.valid_for_read and s.is_blueprint and s.is_blueprint_setup() then bp = s break end
  end
  if not bp then return end
  local mapping = event.mapping and event.mapping.get() or {}
  for index, ent in pairs(mapping) do
    local tags = ent.valid and ent.name == "hyper-factory" and F.blueprint_tags(ent.unit_number)
    if tags then bp.set_blueprint_entity_tags(index, tags) end
  end
end)

local function built(event)
  local e = event.entity
  if e and e.valid and e.name == "hyper-factory" then F.on_built(e, tags_from(event)) end
end

local filter = { { filter = "name", name = "hyper-factory" } }
script.on_event(defines.events.on_built_entity, built, filter)
script.on_event(defines.events.on_robot_built_entity, built, filter)
script.on_event(defines.events.script_raised_built, built, filter)
script.on_event(defines.events.script_raised_revive, built, filter)

local function mined(event)
  if event.entity and event.entity.valid then F.on_mined(event.entity, event.buffer) end
end
script.on_event(defines.events.on_player_mined_entity, mined, filter)
script.on_event(defines.events.on_robot_mined_entity, mined, filter)

local function gone(event)
  local e = event.entity
  if e and e.valid and e.unit_number then F.forget(e.unit_number) end
end
script.on_event(defines.events.on_entity_died, gone, filter)
script.on_event(defines.events.script_raised_destroy, gone, filter)

---------------------------------------------------------------------------------------------------
-- Compression tool

local function find_frame(player)
  local inv = player.get_main_inventory()
  if not inv then return nil end
  for i = 1, #inv do
    local s = inv[i]
    if s.valid_for_read and s.name == "hyper-factory" and not (s.tags and s.tags.plan) then return s end
  end
  return nil
end

local function summary(plan)
  local parts = {}
  for _, s in ipairs(plan.steps) do parts[#parts + 1] = s.count .. "x [recipe=" .. s.recipe .. "]" end
  return table.concat(parts, " ")
end

--- Compress entities: validate, take everything into escrow, remove originals. Returns tags or nil, errors.
local function compress(entities, force)
  local plan, errors = C.compile_entities(entities, force)
  if not plan then return nil, errors end
  local destroy = {}
  for _, e in pairs(entities) do
    if e.valid and (e.type == "assembling-machine" or e.type == "furnace" or e.type == "beacon") and e.force == force then
      destroy[#destroy + 1] = e
    end
  end
  for _, e in ipairs(destroy) do e.destroy({ raise_destroy = true }) end
  return { plan = plan, escrow = plan.escrow, contents = plan.contents }, nil
end

local function on_selected(event, preview)
  if event.item ~= "hyper-factory-compressor" then return end
  local player = game.get_player(event.player_index)
  local tech = player.force.technologies["hyper-factory"]
  if tech and not tech.researched then player.print("Research Hyper Factory first.") return end
  local plan, errors = C.compile_entities(event.entities, player.force)
  if not plan then
    player.print("Cannot compress this selection:")
    for _, err in ipairs(errors) do player.print("  - " .. err) end
    return
  end
  if preview then
    player.print("Would compress: " .. summary(plan))
    return
  end
  local frame
  if settings.global["hyper-factory-require-frame"].value then
    frame = find_frame(player)
    if not frame then player.print("You need an empty Hyper Factory frame in your inventory.") return end
  end
  local tags, errs = compress(event.entities, player.force)
  if not tags then for _, err in ipairs(errs) do player.print(err) end return end
  if frame then frame.count = frame.count - 1 end
  local stack = { name = "hyper-factory", count = 1 }
  local inv = player.get_main_inventory()
  local placed = false
  if inv then
    for i = 1, #inv do
      if not inv[i].valid_for_read then
        inv[i].set_stack(stack)
        inv[i].tags = tags
        pcall(function() inv[i].custom_description = "Packed factory: " .. summary(tags.plan) end)
        placed = true
        break
      end
    end
  end
  if not placed then
    local s = player.surface.spill_item_stack({ position = player.position, stack = stack, force = player.force })
    for _, item in pairs(s or {}) do
      if item.valid and item.stack and item.stack.valid_for_read then item.stack.tags = tags end
    end
  end
  player.print("Compressed into a Hyper Factory: " .. summary(tags.plan))
end

script.on_event(defines.events.on_player_selected_area, function(e) on_selected(e, false) end)
script.on_event(defines.events.on_player_alt_selected_area, function(e) on_selected(e, true) end)

---------------------------------------------------------------------------------------------------
-- GUI

script.on_event(defines.events.on_gui_opened, function(event)
  if event.gui_type ~= defines.gui_type.entity then return end
  local player = game.get_player(event.player_index)
  local id = F.owner_of(event.entity)
  if id then G.open(player, id, event.entity) else G.close(player) end
end)
script.on_event(defines.events.on_gui_closed, function(event)
  G.close(game.get_player(event.player_index))
end)
script.on_event(defines.events.on_gui_click, G.on_click)

---------------------------------------------------------------------------------------------------
-- Remote interface (tests and other mods)

remote.add_interface("hyper-factory", {
  -- Compile without changing anything. Returns plan or nil, errors.
  compile_area = function(surface_index, area, force_name)
    local surface, force = game.surfaces[surface_index], game.forces[force_name]
    local ents = surface.find_entities_filtered({ area = area, force = force, type = { "assembling-machine", "furnace", "beacon" } })
    return C.compile_entities(ents, force)
  end,
  -- Compress an area for real (no frame cost). Returns item tags or nil, errors.
  compress_area = function(surface_index, area, force_name)
    local surface, force = game.surfaces[surface_index], game.forces[force_name]
    local ents = surface.find_entities_filtered({ area = area, force = force, type = { "assembling-machine", "furnace", "beacon" } })
    return compress(ents, force)
  end,
  -- Place a factory from tags. Returns its unit number.
  place = function(surface_index, position, force_name, tags)
    local e = game.surfaces[surface_index].create_entity({ name = "hyper-factory", position = position, force = force_name })
    F.on_built(e, tags)
    return e.unit_number
  end,
  info = function(id)
    local f = storage.factories[id]
    if not f then return nil end
    return { status = f.status, totals = f.totals, pool = f.state and f.state.pool, pending = f.state and f.state.pending,
             progress = f.state and f.state.progress, last = f.last, escrow = f.escrow,
             input = f.input, output = f.output, ports = #(f.ports or {}),
             fluid_in = f.fluid_in, fluid_out = f.fluid_out, needs = f.needs, compiled = f.compiled, credit = f.credit, fluid_stash = f.fluid_stash, heat = f.heat,
             max_power = f.compiled and f.compiled.max_power }
  end,
  unpack = function(id) return F.unpack(id, nil) end,
  blueprint_tags = function(id) return F.blueprint_tags(id) end,
  count = function() return table_size(storage.factories) end,
})
