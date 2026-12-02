local C = require("scripts.compiler")
local F = require("scripts.factory")
local G = require("scripts.gui")
local I = require("scripts.importer")
local P = require("scripts.power")
local M = require("scripts.management")
local L = require("scripts.library")
local PT = require("scripts.pytech")

script.on_init(function()
  F.init_storage()
  PT.refresh_all()
  F.rebuild_buckets()
end)

script.on_configuration_changed(function()
  F.init_storage()
  PT.refresh_all()
  -- Prototypes or mods may have changed: re-validate every plan against the current game (fail closed).
  F.recompile_all()
  F.relayout_all()
  for _, player in pairs(game.players) do G.purge(player) end
  -- Saves before 0.8 had no plan library: keep the plan of every placed factory there.
  for _, f in pairs(storage.factories) do
    if f.plan and not f.plan_ref and f.entity and f.entity.valid then f.plan_ref = F.library_ref(f) end
  end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting and event.setting:find("^hyper%-factory%-") then F.recompile_all() end
end)

local import_done -- defined with the Factory Planner import below
script.on_event(defines.events.on_tick, function(event)
  F.on_tick(event.tick)
  I.on_tick(event.tick, import_done)
end)
-- Research and Pyanodons TURD choices change how fast and how productive the machines in a plan are.
local function research_changed(event)
  local force = event.force or (event.research and event.research.force)
  if not (force and force.valid) then return end
  PT.refresh(force)
  F.recompile_force(force)
end
script.on_event(defines.events.on_research_finished, research_changed)
script.on_event(defines.events.on_research_reversed, research_changed)
script.on_event(defines.events.on_technology_effects_reset, research_changed)
-- A TURD choice is a click in Pyanodons' own window and raises no event: poll its published state.
script.on_nth_tick(300, function()
  for _, force in ipairs(PT.refresh_all()) do F.recompile_force(force) end
end)

---------------------------------------------------------------------------------------------------
-- Building and removing

-- A packed factory item from a save before 0.8 (plan + escrow) wins over blueprint tags (plan only), so its machines
-- are never lost. New buildings are always empty items.
local function tags_from(event)
  local stack = event.stack
  if stack and stack.valid_for_read and stack.is_item_with_tags and stack.tags and stack.tags.plan then return stack.tags end
  local consumed = event.consumed_items
  if consumed and consumed.valid then
    for i = 1, #consumed do
      local s = consumed[i]
      if s.valid_for_read and F.BUILDINGS[s.name] and s.is_item_with_tags and s.tags and s.tags.plan then return s.tags end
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
    local tags = ent.valid and F.BUILDINGS[ent.name] and F.blueprint_tags(ent.unit_number)
    if tags then bp.set_blueprint_entity_tags(index, tags) end
  end
end)

local function built(event)
  local e = event.entity
  if F.is_building(e) then F.on_built(e, tags_from(event)) end
end

local filter = {}
for name in pairs(F.BUILDINGS) do filter[#filter + 1] = { filter = "name", name = name } end
table.sort(filter, function(a, b) return a.name < b.name end)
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

local function summary(plan)
  local parts = {}
  for _, s in ipairs(plan.steps) do parts[#parts + 1] = s.count .. "x " .. C.step_tag(s) end
  for _, g in ipairs(plan.power or {}) do parts[#parts + 1] = g.count .. "x [entity=" .. g.name .. "]" end
  return table.concat(parts, " ")
end

local function compressible(e, force)
  return e.valid and e.force == force and (e.type == "assembling-machine" or e.type == "furnace" or e.type == "mining-drill"
    or e.type == "offshore-pump" or e.type == "beacon" or P.wanted(e))
end

--- Compress entities for the remote interface (tests): validate, take everything into escrow, remove the originals.
-- Returns item tags or nil, errors. Players use the plan library instead (on_selected below).
local function compress(entities, force)
  local plan, errors = C.compile_entities(entities, force)
  if not plan then return nil, errors end
  local destroy = {}
  for _, e in pairs(entities) do if compressible(e, force) then destroy[#destroy + 1] = e end end
  for _, e in ipairs(destroy) do e.destroy({ raise_destroy = true }) end
  return { plan = plan, escrow = plan.escrow, contents = plan.contents }, nil
end

--- Save the plan of built entities in the force's library. Returns the plan id, or nil and errors.
local function save_plan(entities, force, name)
  local plan, errors = C.compile_entities(entities, force)
  if not plan then return nil, errors end
  return L.add(force, name or L.default_name(plan, force), plan, "compressor"), nil
end

-- Select: save the plan and pick the machines up into the player's inventory (with their modules and contents), ready
-- to feed a building. Alt-select: save the plan and leave the machines standing.
local function on_selected(event, pick_up)
  if event.item ~= "hyper-factory-compressor" then return end
  local player = game.get_player(event.player_index)
  local id, errors = save_plan(event.entities, player.force)
  if not id then
    player.print("Cannot make a plan of this selection:")
    for _, err in ipairs(errors) do player.print("  - " .. err) end
    return
  end
  local entry = L.get(player.force, id)
  player.print("Saved to the plan library as \"" .. entry.name .. "\": " .. summary((L.latest(entry))))
  if pick_up then
    local left = 0
    for _, e in pairs(event.entities) do
      if compressible(e, player.force) then
        local ok = pcall(player.mine_entity, e, true)
        if not ok or e.valid then left = left + 1 end
      end
    end
    if left > 0 then player.print(left .. " machines could not be picked up and were left standing.") end
  end
  M.open(player, { tab = "library", selected = id })
end

script.on_event(defines.events.on_player_selected_area, function(e) on_selected(e, true) end)
script.on_event(defines.events.on_player_alt_selected_area, function(e) on_selected(e, false) end)

---------------------------------------------------------------------------------------------------
-- Factory Planner import: the result is a new plan in the library.

import_done = function(job, tags, errors)
  storage.import_results = storage.import_results or {}
  local result = { tags = tags, errors = errors }
  storage.import_results[job.id] = result
  local player = game.get_player(job.player_index)
  local from = storage.import_from and storage.import_from[job.id]
  if storage.import_from then storage.import_from[job.id] = nil end
  if not tags then
    if player and player.valid then
      player.print("Cannot import from Factory Planner:")
      for _, err in ipairs(errors or {}) do player.print("  - " .. err) end
    end
    return
  end
  local skipped = tags.skipped
  tags.skipped = nil
  local unsupported = tags.unsupported
  tags.unsupported = nil
  local force = (job.force and job.force.valid and job.force) or (player and player.valid and player.force) or nil
  if not force then return end
  local name = (type(job.name) == "string" and job.name ~= "") and job.name or L.default_name(tags.plan, force)
  result.plan_id = L.add(force, name, tags.plan, "Factory Planner")
  if not (player and player.valid) then return end
  if unsupported and #unsupported > 0 then
    player.print("Not supported yet, left out of the plan: " .. table.concat(unsupported, ", "))
  end
  if skipped and #skipped > 0 then
    local names = {}
    for _, r in ipairs(skipped) do names[#names + 1] = "[recipe=" .. r .. "]" end
    player.print("Skipped, 0 machines in Factory Planner: " .. table.concat(names, " "))
  end
  player.print("Imported from Factory Planner into the plan library as \"" .. name .. "\": " .. summary(tags.plan))
  if from and storage.factories[from] then
    -- Started from a building's window: back to it, with the plan picker open so the new plan can be bound.
    M.close(player)
    storage.ui_pick = storage.ui_pick or {}
    storage.ui_pick[player.index] = from
    G.open(player, from)
  else
    M.open(player, { tab = "library", selected = result.plan_id })
  end
end

local function import_fp(player)
  local id, err = I.start(player)
  if not id then player.print("Cannot import from Factory Planner: " .. err) end
  return id, err
end

script.on_event(defines.events.on_lua_shortcut, function(event)
  if event.prototype_name == "hyper-factory-import-fp" then import_fp(game.get_player(event.player_index)) end
end)

commands.add_command("hf-import-fp", "Import the open Factory Planner factory into the Hyper Factory plan library.", function(cmd)
  local player = cmd.player_index and game.get_player(cmd.player_index)
  if player then import_fp(player) end
end)

---------------------------------------------------------------------------------------------------
-- GUI

script.on_event(defines.events.on_gui_opened, function(event)
  if event.gui_type ~= defines.gui_type.entity then return end
  local player = game.get_player(event.player_index)
  local id = F.owner_of(event.entity)
  if not id then G.close(player) return end
  -- Opened on purpose from the window's footer: show the port's own inventory with a way back.
  local want = storage.ui_inventory and storage.ui_inventory[event.player_index]
  if want == id then
    storage.ui_inventory[event.player_index] = nil
    G.inventory_bar(player, id, event.entity)
    return
  end
  G.open(player, id)
end)
script.on_event(defines.events.on_gui_closed, function(event)
  local player = game.get_player(event.player_index)
  local el = event.element
  if el and el.valid and el.name == "hyper_factory_panel" then
    G.close(player)
  elseif el and el.valid and el.name == "hyper_factory_management" then
    M.close(player)
  elseif event.entity and F.owner_of(event.entity) then
    local back = player.gui.relative["hyper_factory_back"]
    if back and not storage.ui_inventory_switch then back.destroy() end
  end
end)
script.on_event(defines.events.on_gui_click, G.on_click)
script.on_event(defines.events.on_gui_text_changed, G.on_text)
script.on_event(defines.events.on_gui_confirmed, M.on_text)
script.on_event(defines.events.on_gui_selection_state_changed, M.on_text)
script.on_event(defines.events.on_gui_elem_changed, M.on_elem)
script.on_event(defines.events.on_gui_checked_state_changed, M.on_checked)

-- Click the building itself (as with a chest): open its input port, which shows the panel.
local function open_building(player_index)
  local player = game.get_player(player_index)
  local entity = player and player.selected
  if not F.is_building(entity) then return end
  local f = storage.factories[entity.unit_number]
  if not (f and f.input and f.input.valid) then return end
  if not player.can_reach_entity(entity) then return end
  player.opened = f.input
end
script.on_event("hyper-factory-open", function(event) open_building(event.player_index) end)

-- Shift + P on a hovered factory (or one of its ports) pauses or resumes it.
local function toggle_pause(player_index)
  local player = game.get_player(player_index)
  local entity = player and player.selected
  local id = entity and F.owner_of(entity)
  local f = id and storage.factories[id]
  if not f or not f.plan then return end
  F.set_paused(id, not f.paused)
  player.create_local_flying_text({ text = f.paused and "Hyper Factory paused" or "Hyper Factory resumed", position = entity.position })
  G.refresh(player)
end
script.on_event("hyper-factory-pause", function(event) toggle_pause(event.player_index) end)

-- Ctrl + Shift + F: the overview (buildings and plan library).
local function open_management(player_index)
  local player = game.get_player(player_index)
  if player then M.open(player) end
end
script.on_event("hyper-factory-management", function(event) open_management(event.player_index) end)

---------------------------------------------------------------------------------------------------
-- Remote interface (tests and other mods)

local ALL_TYPES = { "assembling-machine", "furnace", "mining-drill", "offshore-pump", "beacon" }
for _, ty in ipairs(P.TYPE_LIST) do ALL_TYPES[#ALL_TYPES + 1] = ty end

remote.add_interface("hyper-factory", {
  -- Compile without changing anything. Returns plan or nil, errors.
  compile_area = function(surface_index, area, force_name)
    local surface, force = game.surfaces[surface_index], game.forces[force_name]
    local ents = surface.find_entities_filtered({ area = area, force = force, type = ALL_TYPES })
    return C.compile_entities(ents, force)
  end,
  -- Compress an area for real (no frame cost). Returns item tags or nil, errors.
  compress_area = function(surface_index, area, force_name)
    local surface, force = game.surfaces[surface_index], game.forces[force_name]
    local ents = surface.find_entities_filtered({ area = area, force = force, type = ALL_TYPES })
    return compress(ents, force)
  end,
  -- Place a factory from tags (nil: an empty building). `name` picks the size (default the small building).
  -- Returns its unit number.
  place = function(surface_index, position, force_name, tags, name)
    local e = game.surfaces[surface_index].create_entity({ name = name or "hyper-factory", position = position, force = force_name })
    F.on_built(e, tags)
    return e.unit_number
  end,
  info = function(id)
    local f = storage.factories[id]
    if not f then return nil end
    return { status = f.status, totals = f.totals, pool = f.state and f.state.pool, pending = f.state and f.state.pending,
             progress = f.state and f.state.progress, last = f.last, reserve = f.state and f.state.reserve, plan = f.plan, escrow = f.escrow,
             input = f.input, output = f.output, ports = #(f.ports or {}),
             fluid_in = f.fluid_in, fluid_out = f.fluid_out, needs = f.missing, multiplier = f.multiplier, plan_ref = f.plan_ref, size = F.size_of(f).name, paused = f.paused, export = F.exporting(f), exporter = f.exporter, target = f.target, compiled = f.compiled, credit = f.credit, fluid_stash = f.fluid_stash, heat = f.heat,
             max_power = f.compiled and f.compiled.max_power }
  end,
  unpack = function(id) return F.unpack(id, nil) end,
  -- Power export on or off: true or false, reason.
  set_export = function(id, on) return F.set_export(id, on) end,
  -- Add power equipment to a factory: spec = { name, quality?, count, fuel?, fuel_fluid? }. Returns true or false, reason.
  add_power = function(id, spec, player_index) return F.add_power(id, spec, player_index and game.get_player(player_index) or nil) end,
  remove_power = function(id, index) return F.remove_power(id, index) end,
  -- Test hook: scenarios cannot raise on_gui_click (a script may only raise a few built-in events), so they pass the
  -- button here and the real click handler runs exactly as it would for a player.
  -- Test hook: custom inputs cannot be raised by scripts either; runs what a click on the hovered building does.
  open_building = open_building,
  toggle_pause = toggle_pause,
  open_management = open_management,
  -- Add hand-made lines to a factory (or an empty frame): specs = { { machine, recipe | resource, count, fuel? } }.
  add_lines = function(id, specs, player_index) return F.add_lines(id, specs, player_index and game.get_player(player_index) or nil) end,
  remove_line = function(id, index) return F.remove_line(id, index) end,
  set_paused = function(id, paused) return F.set_paused(id, paused) end,
  set_buffer = function(id, key, n) return F.set_buffer(id, key, n) end,
  set_final = function(id, key) return F.set_final(id, key) end,
  take_items = function(id, player_index) return F.take_equipment(id, game.get_player(player_index)) end,
  gui_click = function(element, player_index, shift) G.on_click({ element = element, player_index = player_index, shift = shift }) end,
  gui_elem = function(element, player_index) M.on_elem({ element = element, player_index = player_index }) end,
  gui_confirm = function(element, player_index)
    M.on_text({ element = element, player_index = player_index, name = defines.events.on_gui_confirmed })
  end,
  -- Resize a line of a library plan (n = 0 removes it). Returns the new version or nil, error.
  resize_line = function(force_name, plan_id, index, n)
    local force = game.forces[force_name]
    return L.edit(force, plan_id, function(p) return C.resize_line(p, index, n, force) end)
  end,
  -- The library form's check for power equipment: true or false, reason.
  check_power = function(spec) local ok, err = P.check(spec) return ok ~= nil, err end,
  gui_checked = function(element, player_index) M.on_checked({ element = element, player_index = player_index }) end,
  -- Output multiplier: run n copies of the plan's machines (taken from the input port). Returns true or false, reason.
  set_multiplier = function(id, n) return F.set_target(id, n) end,
  blueprint_tags = function(id) return F.blueprint_tags(id) end,
  count = function() return table_size(storage.factories) end,
  -- Plan library. save_area keeps the built entities standing and returns the plan id or nil, errors.
  save_area = function(surface_index, area, force_name, name)
    local surface, force = game.surfaces[surface_index], game.forces[force_name]
    local ents = surface.find_entities_filtered({ area = area, force = force, type = ALL_TYPES })
    return save_plan(ents, force, name)
  end,
  library = function(force_name) return L.list(game.forces[force_name]) end,
  library_plan = function(force_name, id, n) return L.plan(game.forces[force_name], id, n) end,
  bind = function(id, plan_id, player_index)
    local f = storage.factories[id]
    if not f then return false, "no factory" end
    local plan, n = L.plan(f.entity.force, plan_id)
    if not plan then return false, "no such plan" end
    return F.bind(id, plan, { id = plan_id, n = n }, player_index and game.get_player(player_index) or nil)
  end,
  unbind = function(id, player_index) return F.unbind(id, player_index and game.get_player(player_index) or nil) end,
  -- Start a Factory Planner import for a player (no research or frame checks). Returns a job id or nil, error.
  import_fp = function(player_index) return I.start(game.get_player(player_index)) end,
  -- Result of a finished import: { tags = ..., errors = ... }, or nil while it runs.
  import_result = function(id) return storage.import_results and storage.import_results[id] end,
})
