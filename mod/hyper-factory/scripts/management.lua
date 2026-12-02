-- Overview window, laid out like the original Super Factory one: a "Factories" tab with every building of the
-- player's force (search, state filter, observed output, locate, pause) and a "Plan library" tab (search, details,
-- rename, copy, delete, edit lines and power equipment, import from Factory Planner).
-- Opened with CONTROL + SHIFT + F or from a factory's window.
local C = require("scripts.compiler")
local F = require("scripts.factory")
local L = require("scripts.library")
local P = require("scripts.power")
local I = require("scripts.importer")

local M = {}
local NAME = "hyper_factory_management"
local MUTED = { r = 0.76, g = 0.76, b = 0.72 }
local OK = { r = 0.55, g = 0.92, b = 0.55 }
local WARN = { r = 1, g = 0.72, b = 0.3 }
local FILTERS = { "All", "Working", "Needs attention", "Paused", "Empty" }

local function ui(player)
  storage.ui_mg = storage.ui_mg or {}
  local s = storage.ui_mg[player.index]
  if not s then s = { tab = "factories", query = "", filter = 1, plan_query = "" }; storage.ui_mg[player.index] = s end
  return s
end

function M.compact(n)
  if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
  if n >= 1e4 then return string.format("%.1fk", n / 1e3) end
  if math.abs(n - math.floor(n + 0.5)) < 0.005 then return string.format("%d", math.floor(n + 0.5)) end
  return string.format("%.2f", n)
end

--- Rich-text icon of a pool key (item, fluid with optional "#temperature").
function M.icon(key)
  local name, quality = C.split(key)
  if quality == "fluid" then return "[fluid=" .. (name:match("^[^#]+") or name) .. "]" end
  if quality ~= "normal" then return "[item=" .. name .. ",quality=" .. quality .. "]" end
  return "[item=" .. name .. "]"
end

function M.plan_name(force, ref)
  local e = ref and L.get(force, ref.id)
  if not e then return "(not in the library)" end
  return e.name .. " v" .. ref.n
end

function M.close(player)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
end

local function title_bar(frame, caption)
  local bar = frame.add({ type = "flow", direction = "horizontal" })
  bar.drag_target = frame
  bar.style.horizontal_spacing = 8
  local title = bar.add({ type = "label", caption = caption, style = "frame_title" })
  title.ignored_by_interaction = true
  local filler = bar.add({ type = "empty-widget", style = "draggable_space_header" })
  filler.style.horizontally_stretchable = true
  filler.style.height = 24
  filler.style.right_margin = 4
  filler.ignored_by_interaction = true
  bar.add({ type = "sprite-button", name = "hyper_factory_mg_close", style = "frame_action_button", sprite = "utility/close", tooltip = "Close" })
end

local function state_of(e)
  if not e.plan then return 5 end
  if e.paused then return 4 end
  if e.status == "working" then return 2 end
  return 3
end

-- Observed output per minute of the plan's main product in the last update, and the planned rate.
local function rates(e)
  if not (e.plan and e.compiled) then return nil end
  local products = L.flows(e.compiled)
  local main = products[1]
  if not main then return nil end
  local seen = 0
  if e.last and e.last.produced and (e.last.dt or 0) > 0 then seen = (e.last.produced[main.key] or 0) * 3600 / e.last.dt end
  return main.key, seen, main.rate
end

local function factories_tab(frame, player, s)
  local all = F.list(player.force)
  local list = {}
  local q = s.query ~= "" and s.query:lower() or nil
  for _, e in ipairs(all) do
    local st = state_of(e)
    local name = M.plan_name(player.force, e.plan_ref)
    if (s.filter == 1 or s.filter == st or (s.filter == 3 and st == 3)) and (not q or name:lower():find(q, 1, true)) then
      e.plan_label = e.plan and name or "Empty"
      list[#list + 1] = e
    end
  end
  local tools = frame.add({ type = "flow", direction = "horizontal" })
  tools.style.vertical_align = "center"
  tools.style.horizontal_spacing = 8
  local search = tools.add({ type = "textfield", name = "hf_mg_search", text = s.query, tooltip = "Search by plan name (press Enter)" })
  search.style.width = 180
  tools.add({ type = "drop-down", name = "hf_mg_filter", items = FILTERS, selected_index = s.filter })
  local running, paused = 0, 0
  for _, e in ipairs(all) do if e.paused then paused = paused + 1 elseif e.status == "working" then running = running + 1 end end
  tools.add({ type = "label", caption = string.format("%d buildings, %d working, %d paused", #all, running, paused) }).style.font_color = MUTED
  local sp = tools.add({ type = "empty-widget" })
  sp.style.horizontally_stretchable = true
  tools.add({ type = "button", name = "hyper_factory_mg_pause_all", caption = "Pause shown", style = "mini_button" }).style.minimal_width = 0
  tools.add({ type = "button", name = "hyper_factory_mg_resume_all", caption = "Resume shown", style = "mini_button" }).style.minimal_width = 0

  local deep = frame.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  deep.style.top_margin = 6
  local scroll = deep.add({ type = "scroll-pane", style = "naked_scroll_pane" })
  scroll.style.maximal_height = 460
  scroll.style.minimal_width = 820
  scroll.style.padding = 6
  if #list == 0 then scroll.add({ type = "label", caption = #all == 0 and "No buildings yet." or "No building matches." }).style.font_color = MUTED return end
  local t = scroll.add({ type = "table", column_count = 7, draw_horizontal_lines = true })
  t.style.horizontal_spacing = 10
  for _, h in ipairs({ "Status", "Building", "Plan", "Output / min (planned)", "Location", "", "" }) do
    local l = t.add({ type = "label", caption = h })
    l.style.font = "default-semibold"
  end
  for _, e in ipairs(list) do
    local st = state_of(e)
    local status = e.paused and "paused" or tostring(e.status or "?")
    local sl = t.add({ type = "label", caption = status, tooltip = status })
    sl.style.maximal_width = 170
    sl.style.font_color = (st == 2 and OK) or (st == 3 and WARN) or MUTED
    t.add({ type = "label", caption = e.size.label .. " #" .. e.id })
    local pl = t.add({ type = "label", caption = e.plan_label })
    pl.style.maximal_width = 200
    local key, seen, planned = rates(e)
    t.add({ type = "label", caption = key and string.format("%s %s (%s)", M.icon(key), M.compact(seen), M.compact(planned * (e.multiplier or 0))) or "-" })
    local pos = e.entity.position
    t.add({ type = "label", caption = string.format("[gps=%d,%d,%s]", pos.x, pos.y, e.entity.surface.name) })
    local acts = t.add({ type = "flow", direction = "horizontal" })
    acts.add({ type = "button", name = "hyper_factory_mg_locate", caption = "Locate", style = "mini_button", tags = { factory = e.id } }).style.minimal_width = 0
    acts.add({ type = "button", name = "hyper_factory_open_factory", caption = "Open", style = "mini_button", tags = { factory = e.id } }).style.minimal_width = 0
    if e.plan then
      t.add({ type = "button", name = "hyper_factory_mg_toggle__" .. e.id, caption = e.paused and "Resume" or "Pause", style = "mini_button", tags = { factory = e.id } }).style.minimal_width = 0
    else
      t.add({ type = "empty-widget" })
    end
  end
end

-- How many buildings of the force run a plan entry, by entry id.
local function users(force)
  local n = {}
  for _, e in ipairs(F.list(force)) do
    if e.plan_ref then n[e.plan_ref.id] = (n[e.plan_ref.id] or 0) + 1 end
  end
  return n
end

local function rate_table(parent, heading, rows, mult)
  parent.add({ type = "label", caption = heading, style = "caption_label" }).style.top_margin = 6
  if #rows == 0 then parent.add({ type = "label", caption = "None." }).style.font_color = MUTED return end
  local t = parent.add({ type = "table", column_count = 2 })
  t.style.horizontal_spacing = 12
  for _, r in ipairs(rows) do
    local name = C.split(r.key)
    t.add({ type = "label", caption = M.icon(r.key) .. " " .. (name:match("^[^#]+") or name) })
    local l = t.add({ type = "label", caption = M.compact(r.rate * (mult or 1)) .. " / min" })
    l.style.font_color = MUTED
  end
end

local function step_line(s)
  local machines = {}
  for name, n in pairs(s.machines or {}) do machines[#machines + 1] = M.compact(n) .. "x [entity=" .. name .. "]" end
  table.sort(machines)
  local text = (#machines > 0 and table.concat(machines, " ") or (s.count .. "x")) .. " " .. C.step_tag(s)
  local mods = {}
  for k, n in pairs(s.modules or {}) do mods[#mods + 1] = M.compact(n) .. "x" .. M.icon(k) end
  table.sort(mods)
  if #mods > 0 then text = text .. "  modules " .. table.concat(mods, " ") end
  if s.fuel then text = text .. "  burning [item=" .. s.fuel .. "]" end
  return text
end
M.step_line = step_line

--- Plan details: what it makes, what it needs, its lines with machines and modules, its equipment and power.
-- `editable` adds the remove buttons and the forms (library); `mult` scales the rates (a building's copies).
function M.plan_details(parent, plan, force, opts)
  opts = opts or {}
  local compiled, err = L.compile(plan, force)
  if compiled then
    local products, ingredients = L.flows(compiled)
    rate_table(parent, "Planned products", products, opts.mult)
    rate_table(parent, "Ingredients", ingredients, opts.mult)
  else
    parent.add({ type = "label", caption = "Cannot run: " .. tostring(err) }).style.font_color = WARN
  end
  parent.add({ type = "label", caption = "Lines (per copy)", style = "caption_label" }).style.top_margin = 6
  if #plan.steps == 0 then parent.add({ type = "label", caption = "No lines yet." }).style.font_color = MUTED end
  if opts.editable and #plan.steps > 0 then
    local hint = parent.add({ type = "label", caption = "Edit a line directly: type its number of machines and press Enter (0 removes it), or use - / + / x." })
    hint.style.font = "default-small"
    hint.style.font_color = MUTED
  end
  for i, s in ipairs(plan.steps) do
    local row = parent.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    if opts.editable then
      local tags = { plan = opts.plan_id, index = i }
      row.add({ type = "button", name = "hyper_factory_lib_line_less__" .. i, caption = "-", style = "mini_button", tags = tags,
        tooltip = "One machine less" })
      local tf = row.add({ type = "textfield", name = "hf_line_n__" .. i, text = tostring(s.count), numeric = true,
        allow_decimal = false, allow_negative = false, tags = tags, tooltip = "Machines in this line: type and press Enter" })
      tf.style.width = 50
      row.add({ type = "button", name = "hyper_factory_lib_line_more__" .. i, caption = "+", style = "mini_button", tags = tags,
        tooltip = "One machine more" })
    end
    local l = row.add({ type = "label", caption = step_line(s) })
    l.style.single_line = false
    l.style.maximal_width = opts.editable and 360 or 470
    if opts.editable then
      row.add({ type = "button", name = "hyper_factory_lib_line_remove__" .. i, caption = "x", style = "mini_button", tags = { plan = opts.plan_id, index = i },
        tooltip = "Remove this line" })
    end
  end
  parent.add({ type = "label", caption = "Power equipment (per copy)", style = "caption_label" }).style.top_margin = 6
  if not (plan.power and #plan.power > 0) then parent.add({ type = "label", caption = "None. Power comes from the grid." }).style.font_color = MUTED end
  for i, spec in ipairs(plan.power or {}) do
    local row = parent.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    row.add({ type = "label", caption = P.label(spec) })
    if opts.editable then
      row.add({ type = "button", name = "hyper_factory_lib_gen_remove", caption = "x", style = "mini_button", tags = { plan = opts.plan_id, index = i } })
    end
  end
  parent.add({ type = "label", caption = "Equipment to deliver (per copy)", style = "caption_label" }).style.top_margin = 6
  local eq = {}
  for _, c in ipairs(plan.escrow or {}) do eq[#eq + 1] = c.count .. "x" .. M.icon(C.key(c.name, c.quality)) end
  local el = parent.add({ type = "label", caption = #eq > 0 and table.concat(eq, "  ") or "Nothing." })
  el.style.single_line = false
  el.style.maximal_width = 500
  return compiled
end

local function forms(parent, plan_id)
  parent.add({ type = "line" }).style.top_margin = 6
  parent.add({ type = "label", caption = "Add a line by hand (makes a new version)", style = "caption_label" })
  local help = parent.add({ type = "label", caption = "A line is a group of identical machines. 1: pick the machine. 2: pick what it makes "
    .. "(a recipe, or the ore for a drill). 3: how many machines. 4: fuel, only if it burns fuel. Then Add. "
    .. "Lines added here have no modules or beacons; for those, select built machines with the compressor or import from Factory Planner." })
  help.style.single_line = false
  help.style.maximal_width = 500
  help.style.font_color = MUTED
  -- A table so each field has its title above it; the fields are still direct children of hf_line_form.
  local form = parent.add({ type = "table", column_count = 8, name = "hf_line_form" })
  form.style.horizontal_spacing = 12
  for _, h in ipairs({ "1. Machine", "2. Recipe", "2. Ore (drills)", "2. Fluid (pumps)", "2. Research (labs)", "3. How many", "4. Fuel", "" }) do
    form.add({ type = "label", caption = h }).style.font = "default-small"
  end
  form.add({ type = "choose-elem-button", name = "hf_line_machine", elem_type = "entity",
    elem_filters = { { filter = "type", type = { "assembling-machine", "furnace", "mining-drill", "offshore-pump", "lab" } }, { filter = "hidden", invert = true, mode = "and" } },
    tooltip = "Machine: crafting machine, furnace, mining drill, offshore pump or lab" })
  form.add({ type = "choose-elem-button", name = "hf_line_recipe", elem_type = "recipe", enabled = false,
    tooltip = "What the machine makes. Pick the machine first, then click a recipe in the list below it." })
  form.add({ type = "choose-elem-button", name = "hf_line_resource", elem_type = "entity", enabled = false,
    elem_filters = { { filter = "type", type = "resource" } }, tooltip = "Only for mining drills: the ore it mines" })
  form.add({ type = "choose-elem-button", name = "hf_line_fluid", elem_type = "fluid", enabled = false,
    tooltip = "Only for offshore pumps on fluid tiles: the fluid it pumps (pumps with a fixed fluid ignore it)" })
  form.add({ type = "choose-elem-button", name = "hf_line_tech", elem_type = "technology", enabled = false,
    tooltip = "Only for labs: a technology whose unit cost (packs and time) the lab works at. The factory feeds its research only while the force researches something with exactly that cost." })
  form.add({ type = "textfield", name = "hf_line_count", text = "1", numeric = true, allow_decimal = false, allow_negative = false,
    tooltip = "Number of machines in this line" }).style.width = 60
  form.add({ type = "choose-elem-button", name = "hf_line_fuel", elem_type = "item", enabled = false,
    elem_filters = { { filter = "fuel" } }, tooltip = "Only for machines that burn fuel (empty: coal, else the first allowed fuel)" })
  form.add({ type = "button", name = "hyper_factory_lib_line_add", caption = "Add", style = "confirm_button_without_tooltip",
    tags = { plan = plan_id } }).style.minimal_width = 0
  local ph = parent.add({ type = "label", caption = "Add power equipment (makes a new version)", style = "caption_label" })
  ph.style.top_margin = 8
  local phelp = parent.add({ type = "label", caption = "Generators, solar panels, Py wind turbines and accumulators inside the building. "
    .. "Boilers and burner generators need a fuel (an item or a fluid)." })
  phelp.style.single_line = false
  phelp.style.maximal_width = 500
  phelp.style.font_color = MUTED
  local gen = parent.add({ type = "table", column_count = 4, name = "hf_gen_form" })
  gen.style.horizontal_spacing = 12
  for _, h in ipairs({ "Equipment", "How many", "Fuel", "" }) do
    gen.add({ type = "label", caption = h }).style.font = "default-small"
  end
  gen.add({ type = "choose-elem-button", name = "hf_gen_entity", elem_type = "entity",
    elem_filters = { { filter = "type", type = P.TYPE_LIST }, { filter = "hidden", invert = true, mode = "and" } }, tooltip = "Solar panel, wind turbine, accumulator, boiler, turbine or burner generator" })
  gen.add({ type = "textfield", name = "hf_gen_count", text = "1", numeric = true, allow_decimal = false, allow_negative = false,
    tooltip = "How many of it" }).style.width = 60
  gen.add({ type = "choose-elem-button", name = "hf_gen_fuel", elem_type = "signal", tooltip = "Fuel (boilers, burner generators, gas turbines)" })
  gen.add({ type = "button", name = "hyper_factory_lib_gen_add", caption = "Add", style = "confirm_button_without_tooltip",
    tags = { plan = plan_id } }).style.minimal_width = 0
end

local function library_tab(frame, player, s)
  local force = player.force
  local tools = frame.add({ type = "flow", direction = "horizontal" })
  tools.style.vertical_align = "center"
  tools.style.horizontal_spacing = 8
  local search = tools.add({ type = "textfield", name = "hf_lib_search", text = s.plan_query, tooltip = "Search by name (press Enter)" })
  search.style.width = 180
  local sp = tools.add({ type = "empty-widget" })
  sp.style.horizontally_stretchable = true
  tools.add({ type = "button", name = "hyper_factory_lib_new", caption = "New empty plan" }).style.minimal_width = 0
  tools.add({ type = "button", name = "hyper_factory_lib_import", caption = "Import from Factory Planner",
    tooltip = "Imports the factory open in Factory Planner as a new plan", enabled = remote.interfaces["fp-interface"] ~= nil }).style.minimal_width = 0

  local cols = frame.add({ type = "flow", direction = "horizontal" })
  cols.style.top_margin = 6
  cols.style.horizontal_spacing = 8
  local left = cols.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  local lscroll = left.add({ type = "scroll-pane", style = "naked_scroll_pane" })
  lscroll.style.width = 260
  lscroll.style.height = 480
  lscroll.style.padding = 4
  local list = L.list(force, s.plan_query)
  if not (s.selected and L.get(force, s.selected)) then s.selected = list[1] and list[1].id or nil end
  local used = users(force)
  if #list == 0 then
    local l = lscroll.add({ type = "label", caption = L.count(force) == 0
      and "The library is empty. Select built machines with the compressor shortcut, import from Factory Planner, or make a new plan."
      or "No plan matches." })
    l.style.single_line = false
    l.style.maximal_width = 240
    l.style.font_color = MUTED
  end
  for _, e in ipairs(list) do
    local _, n = L.latest(e)
    local b = lscroll.add({ type = "button", name = "hyper_factory_lib_select__" .. e.id, caption = e.name .. "  v" .. n .. ((used[e.id] or 0) > 0 and ("  (" .. used[e.id] .. " in use)") or ""),
      tags = { plan = e.id }, style = "list_box_item" })
    b.style.horizontally_stretchable = true
    b.style.width = 248
    b.toggled = e.id == s.selected
  end

  local right = cols.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  right.style.width = 560
  right.style.height = 488
  local e = L.get(force, s.selected)
  if not e then right.add({ type = "label", caption = "Select a plan." }).style.font_color = MUTED return end
  local plan, n = L.latest(e)
  local head = right.add({ type = "flow", direction = "horizontal" })
  head.style.vertical_align = "center"
  local name = head.add({ type = "textfield", name = "hf_lib_name", text = e.name, tooltip = "Name (press Enter or Rename)" })
  name.style.width = 170
  head.add({ type = "button", name = "hyper_factory_lib_rename", caption = "Rename", tags = { plan = e.id } }).style.height = 24
  head.add({ type = "button", name = "hyper_factory_lib_copy", caption = "Copy", tags = { plan = e.id } }).style.height = 24
  head.add({ type = "button", name = "hyper_factory_lib_delete", caption = "Delete", tags = { plan = e.id },
    tooltip = "Buildings that run this plan keep their copy" }).style.height = 24
  local body = right.add({ type = "scroll-pane", style = "naked_scroll_pane" })
  body.style.maximal_height = 420
  body.style.horizontally_stretchable = true
  local compiled = L.compile(plan, force)
  local fit, why
  if compiled then fit, why = L.smallest(compiled) end
  local info = body.add({ type = "label", caption = string.format("Version %d · from %s · %d machines, %d beacons · smallest building: %s · %d buildings use it",
    n, e.source, plan.machine_count or 0, plan.beacon_count or 0, fit and fit.label or (why or "-"), used[e.id] or 0) })
  info.style.single_line = false
  info.style.maximal_width = 520
  info.style.font_color = MUTED
  M.plan_details(body, plan, force, { editable = true, plan_id = e.id })
  forms(body, e.id)
end

--- Open (or rebuild) the window. `opts` may set { tab = "factories" | "library", selected = plan id }.
function M.open(player, opts)
  local s = ui(player)
  if opts then
    if opts.tab then s.tab = opts.tab end
    if opts.selected then s.selected = opts.selected end
  end
  M.close(player)
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  frame.auto_center = true
  title_bar(frame, "Hyper Factory overview")
  local tabs = frame.add({ type = "flow", direction = "horizontal" })
  tabs.style.horizontal_spacing = 4
  for i, t in ipairs({ { "factories", "Factories (" .. #F.list(player.force) .. ")" }, { "library", "Plan library (" .. L.count(player.force) .. ")" } }) do
    local b = tabs.add({ type = "button", name = "hyper_factory_mg_tab__" .. i, caption = t[2], tags = { tab = t[1] } })
    b.toggled = s.tab == t[1]
  end
  if s.tab == "library" then library_tab(frame, player, s) else factories_tab(frame, player, s) end
  frame.force_auto_center()
  player.opened = frame
end

function M.refresh(player)
  if player.gui.screen[NAME] then M.open(player) end
end

local function form_value(el, name)
  local form = el.parent
  return form and form[name]
end

-- Library edits. Each returns true or false, reason.
local function add_line(player, el)
  local form = el.parent
  local machine = form["hf_line_machine"].elem_value
  if not machine then return false, "choose the machine first" end
  local spec = { machine = machine, count = tonumber(form["hf_line_count"].text) or 0,
                 recipe = form["hf_line_recipe"].elem_value, resource = form["hf_line_resource"].elem_value, fluid = form["hf_line_fluid"].elem_value, research = form["hf_line_tech"].elem_value,
                 fuel = form["hf_line_fuel"].elem_value }
  local n, err = L.edit(player.force, el.tags.plan, function(p) return C.add_lines(p, { spec }, player.force) end)
  return n ~= nil, err
end

local function add_power(player, el)
  local form = el.parent
  local entity = form["hf_gen_entity"].elem_value
  if not entity then return false, "choose the equipment to add first" end
  local spec = { name = entity, count = tonumber(form["hf_gen_count"].text) or 1 }
  local fuel = form["hf_gen_fuel"].elem_value
  if fuel then
    if fuel.type == "fluid" then spec.fuel_fluid = fuel.name else spec.fuel = fuel.name end
  end
  local n, err = L.edit(player.force, el.tags.plan, function(p) return C.add_power(p, spec) end)
  return n ~= nil, err
end

--- Start a Factory Planner import for a player; the result lands in the library (control.lua). Returns id or nil, error.
function M.import_fp(player)
  local id, err = I.start(player)
  if not id then player.print("Cannot import from Factory Planner: " .. tostring(err)) end
  return id, err
end

--- Handle a click. Returns true when the element belonged to this window.
function M.on_click(event)
  local el = event.element
  local name = el and el.valid and (el.name:gsub("__%d+$", ""))
  if not (name and (name:find("^hyper_factory_mg_") or name:find("^hyper_factory_lib_"))) then return false end
  local player = game.get_player(event.player_index)
  local s = ui(player)
  local force = player.force
  local ok, err = true, nil
  if name == "hyper_factory_mg_close" then M.close(player) return true
  elseif name == "hyper_factory_mg_tab" then s.tab = el.tags.tab
  elseif name == "hyper_factory_mg_toggle" then
    local f = storage.factories[el.tags.factory]
    if f then F.set_paused(el.tags.factory, not f.paused) end
  elseif name == "hyper_factory_mg_pause_all" or name == "hyper_factory_mg_resume_all" then
    local pause = name == "hyper_factory_mg_pause_all"
    local q = s.query ~= "" and s.query:lower() or nil
    for _, e in ipairs(F.list(force)) do
      local st = state_of(e)
      local label = M.plan_name(force, e.plan_ref):lower()
      if e.plan and (s.filter == 1 or s.filter == st) and (not q or label:find(q, 1, true)) then F.set_paused(e.id, pause) end
    end
  elseif name == "hyper_factory_mg_locate" then
    local f = storage.factories[el.tags.factory]
    if f and f.entity.valid then
      local done = pcall(function()
        player.set_controller({ type = defines.controllers.remote, position = f.entity.position, surface = f.entity.surface })
      end)
      if done then M.close(player) return true end
      local p = f.entity.position
      player.print(string.format("Hyper Factory #%d: [gps=%d,%d,%s]", el.tags.factory, p.x, p.y, f.entity.surface.name))
    end
  elseif name == "hyper_factory_lib_select" then s.selected = el.tags.plan
  elseif name == "hyper_factory_lib_new" then
    s.selected = L.add(force, nil, C.new_plan(), "by hand")
    s.tab = "library"
  elseif name == "hyper_factory_lib_import" then
    M.import_fp(player)
  elseif name == "hyper_factory_lib_rename" then
    local field = form_value(el, "hf_lib_name")
    ok, err = L.rename(force, el.tags.plan, field and field.text)
  elseif name == "hyper_factory_lib_copy" then
    local id = L.copy(force, el.tags.plan)
    if id then s.selected = id end
  elseif name == "hyper_factory_lib_delete" then
    ok, err = L.delete(force, el.tags.plan)
    s.selected = nil
  elseif name == "hyper_factory_lib_line_add" then ok, err = add_line(player, el)
  elseif name == "hyper_factory_lib_gen_add" then ok, err = add_power(player, el)
  elseif name == "hyper_factory_lib_line_remove" then
    local n, e2 = L.edit(force, el.tags.plan, function(p) return C.remove_line(p, el.tags.index, force) end)
    ok, err = n ~= nil, e2
  elseif name == "hyper_factory_lib_line_less" or name == "hyper_factory_lib_line_more" then
    local step = name == "hyper_factory_lib_line_more" and 1 or -1
    local n, e2 = L.edit(force, el.tags.plan, function(p)
      local st = p.steps[el.tags.index]
      return C.resize_line(p, el.tags.index, (st and st.count or 0) + step, force)
    end)
    ok, err = n ~= nil, e2
  elseif name == "hyper_factory_lib_gen_remove" then
    local n, e2 = L.edit(force, el.tags.plan, function(p) return C.remove_power(p, el.tags.index) end)
    ok, err = n ~= nil, e2
  else
    return false
  end
  if not ok then player.print("Cannot do that: " .. tostring(err)) end
  M.open(player)
  return true
end

local function keys(t)
  local out = {}
  if t then for k, v in pairs(t) do out[#out + 1] = type(k) == "string" and k or v end end
  return out
end

-- Whether a recipe has one of a machine's crafting categories (Factorio 2.1: a recipe can have several).
local function machine_makes(cats, rp)
  for _, c in ipairs(keys(rp.categories)) do if cats[c] then return true end end
  return false
end

-- Recipes a machine can make, as Factory Planner lists them: only researched ones unless `all`, never hidden ones,
-- in the game's own order (group, subgroup, recipe).
local function machine_recipes(proto, force, all)
  local cats = {}
  for _, c in ipairs(keys(proto.crafting_categories)) do cats[c] = true end
  local out = {}
  for _, r in pairs(force.recipes) do
    local rp = r.prototype
    if not rp.hidden and (all or r.enabled) and machine_makes(cats, rp) then out[#out + 1] = rp end
  end
  table.sort(out, function(a, b)
    if a.group.order ~= b.group.order then return a.group.order < b.group.order end
    if a.subgroup.order ~= b.subgroup.order then return a.subgroup.order < b.subgroup.order end
    if a.order ~= b.order then return a.order < b.order end
    return a.name < b.name
  end)
  return out
end

local PICK = "hf_recipe_pick"

--- The recipe list under the line form, for the machine chosen in it.
local function render_recipe_pick(form, player)
  local parent = form.parent
  local old = parent[PICK]
  local head0 = old and old["hf_recipe_head"]
  local all = head0 and head0["hf_recipe_all"] and head0["hf_recipe_all"].state or false
  if old then old.destroy() end
  local mname = form["hf_line_machine"].elem_value
  local proto = mname and prototypes.entity[mname]
  if not proto or proto.type == "mining-drill" or proto.type == "offshore-pump" or proto.type == "lab" then return end
  local list = machine_recipes(proto, player.force, all)
  local box = parent.add({ type = "flow", direction = "vertical", name = PICK, index = form.get_index_in_parent() + 1 })
  local head = box.add({ type = "flow", direction = "horizontal", name = "hf_recipe_head" })
  head.style.vertical_align = "center"
  head.add({ type = "label", caption = string.format("Recipes for [entity=%s] (%d): click one", mname, #list) }).style.font = "default-small"
  head.add({ type = "checkbox", name = "hf_recipe_all", state = all, caption = "Show not researched",
    tooltip = "Also list recipes your force has not researched yet" })
  if #list == 0 then
    box.add({ type = "label", caption = all and "This machine makes no recipes." or "No researched recipe for this machine yet." }).style.font_color = MUTED
    return
  end
  local frame = box.add({ type = "frame", style = "inside_deep_frame" })
  local sc = frame.add({ type = "scroll-pane", style = "naked_scroll_pane" })
  sc.style.maximal_height = 200
  sc.style.width = 500
  local grid = sc.add({ type = "table", column_count = 12, name = "hf_recipe_grid" })
  local chosen = form["hf_line_recipe"].elem_value
  for i, rp in ipairs(list) do
    local researched = player.force.recipes[rp.name].enabled
    local b = grid.add({ type = "sprite-button", name = "hf_pick_recipe__" .. i, sprite = "recipe/" .. rp.name,
      tags = { recipe = rp.name }, elem_tooltip = { type = "recipe", name = rp.name },
      style = rp.name == chosen and "yellow_slot_button" or (researched and "slot_button" or "red_slot_button") })
    b.toggled = false
  end
end

--- A click in the recipe list: the recipe goes into the form. Returns true when it was one.
function M.on_pick(event)
  local el = event.element
  if not (el and el.valid) then return false end
  local name = el.name:gsub("__%d+$", "")
  if name ~= "hf_pick_recipe" then return false end
  local box = el.parent.parent.parent.parent   -- grid < scroll < frame < pick box
  local form = box.parent["hf_line_form"]
  if not form then return true end
  form["hf_line_recipe"].elem_value = el.tags.recipe
  render_recipe_pick(form, game.get_player(event.player_index))
  return true
end

--- The "Show not researched" box. Returns true when it was it.
function M.on_checked(event)
  local el = event.element
  if not (el and el.valid and el.name == "hf_recipe_all") then return false end
  local form = el.parent.parent.parent["hf_line_form"]
  if form then render_recipe_pick(form, game.get_player(event.player_index)) end
  return true
end

--- A machine picked in the line form: switch on only the fields it uses, and list only its recipes and fuels.
--- Returns true when the element belonged to this window.
function M.on_elem(event)
  local el = event.element
  if not (el and el.valid and el.name == "hf_line_machine") then return false end
  local form = el.parent
  local recipe, resource, fuel = form["hf_line_recipe"], form["hf_line_resource"], form["hf_line_fuel"]
  local proto = el.elem_value and prototypes.entity[el.elem_value]
  local drill = proto and proto.type == "mining-drill"
  local pump = proto and proto.type == "offshore-pump"
  local lab = proto and proto.type == "lab"
  local tech = form["hf_line_tech"]
  tech.enabled = lab or false
  if not tech.enabled then tech.elem_value = nil end
  local fluid = form["hf_line_fluid"]
  fluid.enabled = pump and not C.pump_fluid(proto) or false
  if not fluid.enabled then fluid.elem_value = nil end
  recipe.enabled = false   -- chosen from the list of researched recipes under the form
  resource.enabled = drill or false
  if drill or pump or lab or not proto then recipe.elem_value = nil end
  if not resource.enabled then resource.elem_value = nil end
  if proto and not drill and not pump and not lab and recipe.elem_value then
    -- Keep the recipe only if the new machine can make it.
    local cats = {}
    for _, c in ipairs(keys(proto.crafting_categories)) do cats[c] = true end
    if not machine_makes(cats, prototypes.recipe[recipe.elem_value]) then recipe.elem_value = nil end
  end
  render_recipe_pick(form, game.get_player(event.player_index))
  local burner = proto and proto.burner_prototype
  fuel.enabled = burner ~= nil
  if not burner then
    fuel.elem_value = nil
  else
    local filters = {}
    for _, c in ipairs(keys(burner.fuel_categories)) do filters[#filters + 1] = { filter = "fuel-category", ["fuel-category"] = c, mode = "or" } end
    if #filters > 0 then pcall(function() fuel.elem_filters = filters end) end
  end
  return true
end

--- Enter in a text field, or a new filter choice. Returns true when the element belonged to this window.
function M.on_text(event)
  local el = event.element
  local name = el and el.valid and (el.name:gsub("__%d+$", ""))
  if name ~= "hf_mg_search" and name ~= "hf_lib_search" and name ~= "hf_lib_name" and name ~= "hf_mg_filter" and name ~= "hf_line_n" then return false end
  local player = game.get_player(event.player_index)
  local s = ui(player)
  if name == "hf_line_n" then
    if event.name == defines.events.on_gui_confirmed or event.name == nil then
      local n, err = L.edit(player.force, el.tags.plan, function(p) return C.resize_line(p, el.tags.index, tonumber(el.text), player.force) end)
      if not n then player.print("Cannot do that: " .. tostring(err)) end
    end
  elseif name == "hf_mg_search" then s.query = el.text
  elseif name == "hf_lib_search" then s.plan_query = el.text
  elseif name == "hf_mg_filter" then s.filter = el.selected_index
  else
    local ok, err = L.rename(player.force, s.selected, el.text)
    if not ok then player.print("Cannot rename: " .. tostring(err)) end
  end
  M.open(player)
  return true
end

return M
