-- The building window, laid out like the original Super Factory one. An empty building shows the plans of the
-- library that fit it and a Bind button. A bound one shows its plan (change, update to a newer version, unbind), a
-- status card (pause, multiplier), copies-running and live-power cards, filter tabs (All, Products, Ingredients,
-- Equipment, Power), item tables with icons, and a footer with the port inventories.
local C = require("scripts.compiler")
local F = require("scripts.factory")
local P = require("scripts.power")
local M = require("scripts.management")
local L = require("scripts.library")

local G = {}
local NAME = "hyper_factory_panel"
local BACK = "hyper_factory_back"
local WIDTH = 580
local TABS = {
  { "overview", "All" }, { "products", "Products" }, { "ingredients", "Ingredients" },
  { "equipment", "Equipment" }, { "power", "Power" },
}
local MUTED = { r = 0.76, g = 0.76, b = 0.72 }
local OK = { r = 0.55, g = 0.92, b = 0.55 }
local WARN = { r = 1, g = 0.72, b = 0.3 }
local BLUE = { r = 0.35, g = 0.78, b = 0.95 }

local function watts(joules, ticks) return ticks > 0 and joules * 60 / ticks or 0 end

local function compact(n)
  if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
  if n >= 1e4 then return string.format("%.1fk", n / 1e3) end
  if math.abs(n - math.floor(n + 0.5)) < 0.005 then return string.format("%d", math.floor(n + 0.5)) end
  return string.format("%.2f", n)
end

local function power_text(w)
  if w >= 1e6 then return string.format("%.2f MW", w / 1e6) end
  if w >= 1e3 then return string.format("%.1f kW", w / 1e3) end
  return string.format("%.0f W", w)
end

local function current_tab(player, f)
  storage.ui_tab = storage.ui_tab or {}
  local tab = storage.ui_tab[player.index]
  local valid = false
  for _, t in ipairs(TABS) do if t[1] == tab then valid = true end end
  if not valid then tab = "overview" end
  return tab
end

-- Sprite, quality and localised name of a pool key (items and fluids; fluid keys may carry a "#temperature").
local function describe_key(key)
  local name, quality = C.split(key)
  if quality == "fluid" then
    name = name:match("^[^#]+") or name
    local p = prototypes.fluid[name]
    return p and ("fluid/" .. name) or "utility/warning_icon", nil, p and p.localised_name or name
  end
  local p = prototypes.item[name]
  return p and ("item/" .. name) or "utility/warning_icon", (quality ~= "normal" and prototypes.quality[quality]) and quality or nil,
    p and p.localised_name or name
end

-- Net flow of the running plan per minute (all copies), with what the factory holds inside.
local function net_flows(f)
  local products, ingredients = L.flows(f.compiled)
  for _, r in ipairs(products) do r.stock = f.state.pool[r.key] or 0; r.pending = f.state.pending[r.key] or 0 end
  for _, r in ipairs(ingredients) do r.stock = f.state.pool[r.key] or 0 end
  return products, ingredients
end

local function icon_cell(parent, sprite, quality, name, width)
  local cell = parent.add({ type = "flow", direction = "horizontal" })
  cell.style.width = width
  cell.style.vertical_align = "center"
  cell.style.horizontal_spacing = 6
  local icon = cell.add({ type = "sprite-button", sprite = sprite, quality = quality, style = "slot_button", ignored_by_interaction = true })
  icon.style.width, icon.style.height = 24, 24
  local label = cell.add({ type = "label", caption = name })
  label.style.single_line = true
  label.style.maximal_width = width - 32
  return label
end

local function number_cell(parent, caption, color)
  local l = parent.add({ type = "label", caption = caption })
  l.style.minimal_width, l.style.maximal_width = 96, 96
  l.style.horizontal_align = "right"
  if color then l.style.font_color = color end
  return l
end

local function table_of(body, heading, headers, widths)
  local h = body.add({ type = "label", caption = heading, style = "caption_label" })
  h.style.top_margin = 8
  local t = body.add({ type = "table", column_count = #headers, draw_horizontal_lines = true })
  t.style.horizontal_spacing = 10
  t.style.vertical_spacing = 2
  for i, caption in ipairs(headers) do
    local l = t.add({ type = "label", caption = caption })
    l.style.font = "default-semibold"
    l.style.font_color = { r = 0.88, g = 0.88, b = 0.84 }
    local w = widths and widths[i]
    if i == 1 then l.style.width = w or 280 else l.style.minimal_width, l.style.maximal_width = w or 96, w or 96; l.style.horizontal_align = "right" end
  end
  return t
end

-- Rates are shown per tick, per second or per minute, as each player picks (flows are per minute).
local UNITS = { { "tick", "/tick", "Per tick", 3600 }, { "second", "/s", "Per second", 60 }, { "minute", "/min", "Per minute", 1 } }
local function rate_unit(player)
  storage.ui_rate = storage.ui_rate or {}
  local u = storage.ui_rate[player.index]
  for _, x in ipairs(UNITS) do if x[1] == u then return x end end
  return UNITS[3]
end
local function rate_text(per_minute, unit)
  local v = per_minute / unit[4]
  if v ~= 0 and math.abs(v) < 0.01 then return string.format("%.4f", v) end
  return compact(v)
end

-- Products: what is held in the output inventory, a buffer limit for each byproduct and a star that marks the final
-- product, which is never limited (scripts/factory.lua, F.set_buffer / F.set_final).
local function products_section(body, rows, unit, f, id)
  if #rows == 0 then body.add({ type = "label", caption = "No entries in this category." }).style.font_color = MUTED return end
  local inv = f.output and f.output.valid and f.output.get_inventory(defines.inventory.chest)
  local widths = { 190, 78, 78, 70, 40 }
  local note = body.add({ type = "label", caption = "Mark one product as final with the star: it is never limited. For a byproduct, type the most you want to keep (output inventory included); its machines stop when it is reached. Empty means no limit." })
  note.style.font_color = MUTED
  local t = table_of(body, "Products and byproducts (" .. #rows .. ")", { "Name", unit[3], "Held", "Limit", "Final" }, widths)
  for i, r in ipairs(rows) do
    local sprite, quality, name = describe_key(r.key)
    icon_cell(t, sprite, quality, name, widths[1])
    number_cell(t, rate_text(r.rate, unit)).style.minimal_width = widths[2]
    local name_, q_ = C.split(r.key)
    local held = r.pending + ((inv and not C.is_fluid(r.key)) and inv.get_item_count({ name = name_, quality = q_ }) or 0)
    local hl = number_cell(t, compact(held), r.pending > 0 and WARN or nil)
    hl.style.minimal_width, hl.style.maximal_width = widths[3], widths[3]
    hl.tooltip = r.pending > 0 and ("Waiting for output space: " .. compact(r.pending)) or nil
    local final = f.final == r.key
    local inside = f.compiled and f.compiled.internal and f.compiled.internal[r.key] and not (f.compiled.spill and f.compiled.spill[r.key])
    if C.is_fluid(r.key) or final or inside then
      local l = t.add({ type = "label", caption = final and "no limit" or "-" })
      if inside then l.tooltip = "The factory also uses this inside, so it is not limited." end
      l.style.minimal_width, l.style.maximal_width = widths[4], widths[4]
      l.style.horizontal_align = "right"
      l.style.font_color = MUTED
    else
      local tf = t.add({ type = "textfield", name = "hyper_factory_buffer_" .. i, numeric = true, allow_decimal = false, allow_negative = false,
        text = f.buffer and f.buffer[r.key] and tostring(f.buffer[r.key]) or "", tags = { factory = id, key = r.key },
        tooltip = "Most of this byproduct to keep (output inventory included). Empty: no limit." })
      tf.style.width = widths[4]
    end
    local star = t.add({ type = "button", name = "hyper_factory_final_" .. i, caption = "*", style = "mini_button", toggled = final,
      tags = { factory = id, key = r.key }, tooltip = final and "The final product. Click to unmark it." or "Mark as the final product (never limited)" })
    star.style.minimal_width, star.style.width = widths[5], widths[5]
  end
end

local function ingredients_section(body, rows, unit)
  if #rows == 0 then body.add({ type = "label", caption = "No entries in this category." }).style.font_color = MUTED return end
  local t = table_of(body, "Ingredients (" .. #rows .. ")", { "Name", "Need " .. unit[3]:lower(), "Buffered" })
  for _, r in ipairs(rows) do
    local sprite, quality, name = describe_key(r.key)
    icon_cell(t, sprite, quality, name, 280)
    number_cell(t, rate_text(r.rate, unit))
    number_cell(t, compact(r.stock), r.stock <= 0 and WARN or nil)
  end
end

local function equipment_section(body, f)
  local held = {}
  for _, c in ipairs(f.escrow or {}) do held[C.key(c.name, c.quality)] = (held[C.key(c.name, c.quality)] or 0) + c.count end
  local rows = {}
  for _, c in ipairs(f.plan.escrow or {}) do
    local k = C.key(c.name, c.quality)
    rows[#rows + 1] = { key = k, need = c.count * (f.target or 1), have = held[k] or 0 }
  end
  if #rows == 0 then body.add({ type = "label", caption = "No entries in this category." }).style.font_color = MUTED return end
  table.sort(rows, function(a, b) return a.key < b.key end)
  local ready = 0
  for _, r in ipairs(rows) do if r.have >= r.need then ready = ready + 1 end end
  local t = table_of(body, string.format("Equipment and modules (%d / %d ready)", ready, #rows), { "Name", "Required", "On hand" })
  for _, r in ipairs(rows) do
    local sprite, quality, name = describe_key(r.key)
    icon_cell(t, sprite, quality, name, 280)
    number_cell(t, compact(r.need))
    number_cell(t, compact(r.have), r.have < r.need and WARN or nil)
  end
  local h = body.add({ type = "label", caption = "Lines: machines and modules (per copy)", style = "caption_label" })
  h.style.top_margin = 8
  for _, s in ipairs(f.plan.steps) do
    local l = body.add({ type = "label", caption = M.step_line(s) })
    l.style.single_line = false
    l.style.maximal_width = WIDTH - 50
  end
end

-- Power equipment: what the plan carries and what it made in the last update. It is edited in the plan library.
function G.power_section(frame, f, id)
  frame.add({ type = "label", caption = "Power equipment (per copy of the plan)", style = "caption_label" })
  local pw = f.compiled and f.compiled.power
  for _, spec in ipairs(f.plan.power or {}) do frame.add({ type = "label", caption = P.label(spec) }) end
  if not (f.plan.power and #f.plan.power > 0) then
    frame.add({ type = "label", caption = "None. The factory takes all its power from the grid." })
  end
  local last = f.last
  if pw and last then
    local grid = watts(last.energy_grid or 0, last.dt)
    local made = watts((last.generated or 0) + (last.free_used or 0) + (last.reserve_used or 0), last.dt)
    frame.add({ type = "label", caption = string.format("Last update: own power %.2f MW, from the grid %.2f MW, to the grid %.2f MW, reserve %.1f MJ, lost %.2f MW",
      made / 1e6, grid / 1e6, watts(last.exported or 0, last.dt) / 1e6, (f.state.reserve or 0) / 1e6, watts(last.energy_lost or 0, last.dt) / 1e6) })
  end
  if f.plan.power and #f.plan.power > 0 then
    local b = frame.add({ type = "button", name = "hyper_factory_export", tags = { factory = id },
      caption = F.exporting(f) and "Export surplus power to the grid: ON" or "Export surplus power to the grid: OFF",
      tooltip = "When on, what the factory's own power equipment makes beyond its needs goes to the electric network the building is connected to. Generators burn fuel only for the power the network actually takes." })
    b.style.top_margin = 4
  end
  local note = frame.add({ type = "label", caption = "Add or remove power equipment in the plan library, then update this building to the new version." })
  note.style.font_color = MUTED
end

-- Plans of the library as rows with a Bind button; plans that do not fit this building say which one they need.
local function plan_picker(parent, player, f, id)
  local force = player.force
  local size = F.size_of(f)
  local list = L.list(force)
  local tools = parent.add({ type = "flow", direction = "horizontal" })
  tools.style.horizontal_spacing = 8
  local has_fp = remote.interfaces["fp-interface"] ~= nil
  tools.add({ type = "button", name = "hyper_factory_import_fp", caption = "Import from Factory Planner", tags = { factory = id },
    enabled = has_fp, tooltip = has_fp and "Import the factory open in Factory Planner as a new plan, then bind it here"
      or "Factory Planner is not installed" }).style.minimal_width = 0
  tools.add({ type = "button", name = "hyper_factory_open_library", caption = "Plan library" }).style.minimal_width = 0
  if #list == 0 then
    local l = parent.add({ type = "label", caption = "The plan library is empty. Select built machines with the compressor shortcut, import a factory from Factory Planner, or make a plan by hand in the library." })
    l.style.single_line = false
    l.style.maximal_width = WIDTH - 50
    return
  end
  local t = parent.add({ type = "table", column_count = 4, draw_horizontal_lines = true })
  t.style.horizontal_spacing = 10
  for _, e in ipairs(list) do
    local plan, n = L.latest(e)
    local compiled, err = L.compile(plan, force)
    local fits, why = false, err
    local products = {}
    if compiled then
      fits, why = L.fits(compiled, size)
      for i, r in ipairs((L.flows(compiled))) do if i <= 4 then products[#products + 1] = M.icon(r.key) end end
    end
    local nl = t.add({ type = "label", caption = e.name .. "  v" .. n })
    nl.style.width = 170
    t.add({ type = "label", caption = table.concat(products, " ") }).style.width = 90
    local note = t.add({ type = "label", caption = fits and (plan.machine_count or 0) .. " machines" or tostring(why) })
    note.style.width = 130
    note.style.single_line = false
    if not fits then note.style.font_color = WARN end
    local current = f.plan_ref and f.plan_ref.id == e.id and f.plan_ref.n == n
    local bb = t.add({ type = "button", name = "hyper_factory_bind__" .. e.id, caption = current and "Bound" or "Bind",
      enabled = fits and not current, tags = { factory = id, plan = e.id } })
    bb.style.minimal_width = 64
    bb.style.height = 24
  end
end

-- A card like the original's: a caption on the left, a value on the right and a bar underneath.
local function card(parent, width, caption, value, fraction, color)
  local c = parent.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  c.style.padding = 8
  c.style.width = width
  local head = c.add({ type = "flow", direction = "horizontal" })
  head.style.horizontally_stretchable = true
  head.style.vertical_align = "center"
  local left = head.add({ type = "label", caption = caption })
  left.style.font = "default-small"
  local spacer = head.add({ type = "empty-widget" })
  spacer.style.horizontally_stretchable = true
  local right = head.add({ type = "label", caption = value })
  right.style.font = "default-small"
  right.style.font_color = MUTED
  local bar = c.add({ type = "progressbar", value = math.max(0, math.min(1, fraction)) })
  bar.style.width = width - 16
  bar.style.height = 12
  bar.style.bar_width = 12
  bar.style.top_margin = 6
  bar.style.color = color
  return c, left, right
end

-- Old versions (0.7) left windows in saves under other names or anchors, which then showed stale data next to
-- the port inventories. Anything of ours in the relative layer is removed with the current bar.
local function ours(el)
  local n = el.name or ""
  return n:find("^hyper_factory") or n:find("^hf_") or (el.tags and el.tags.factory) or el.caption == "Hyper Factory"
end

--- A buffer limit typed into the products table (the field keeps what is typed; no rebuild while typing).
function G.on_text(event)
  local el = event.element
  if not (el and el.valid and el.name:find("^hyper_factory_buffer_")) then return end
  F.set_buffer(el.tags.factory, el.tags.key, tonumber(el.text))
end

function G.close(player)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  for _, el in pairs(player.gui.relative.children) do
    if el.valid and ours(el) then el.destroy() end
  end
end

--- Remove every window of this mod a player has (after a mod update; old saves may hold stale ones).
function G.purge(player)
  G.close(player)
  for _, el in pairs(player.gui.screen.children) do
    if el.valid and (el.name or ""):find("^hyper_factory") and el.name ~= "hyper_factory_management" then el.destroy() end
  end
end

function G.open(player, id)
  G.close(player)
  local f = storage.factories[id]
  if not f then return end
  local size = F.size_of(f)
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical", tags = { factory = id } })
  frame.auto_center = true
  frame.style.width = WIDTH
  frame.style.padding = 10

  -- Title bar: title, drag area, overview, close.
  local bar = frame.add({ type = "flow", direction = "horizontal" })
  bar.style.vertical_align = "center"
  bar.style.horizontally_stretchable = true
  bar.add({ type = "label", caption = "Hyper Factory (" .. size.label .. ") · #" .. id, style = "frame_title", ignored_by_interaction = true })
  local drag = bar.add({ type = "empty-widget", style = "draggable_space_header" })
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = frame
  local mg = bar.add({ type = "button", name = "hyper_factory_open_management", caption = "Overview", tags = { factory = id },
    tooltip = "All buildings and the plan library (Ctrl + Shift + F)" })
  mg.style.minimal_width = 0
  local x = bar.add({ type = "sprite-button", name = "hyper_factory_close", sprite = "utility/close", style = "frame_action_button", tooltip = "Close" })
  x.style.left_margin = 4

  storage.ui_pick = storage.ui_pick or {}
  local picking = storage.ui_pick[player.index] == id

  -- Plan card: which plan runs here, and the ways to change it.
  local pc = frame.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  pc.style.padding = 8
  pc.style.top_margin = 4
  pc.style.horizontally_stretchable = true
  local prow = pc.add({ type = "flow", direction = "horizontal" })
  prow.style.vertical_align = "center"
  prow.style.horizontal_spacing = 4
  if f.plan then
    prow.add({ type = "label", caption = "Plan: " .. M.plan_name(player.force, f.plan_ref), style = "caption_label" })
    local sp0 = prow.add({ type = "empty-widget" })
    sp0.style.horizontally_stretchable = true
    local entry = f.plan_ref and L.get(player.force, f.plan_ref.id)
    if entry then
      local _, latest = L.latest(entry)
      if latest > f.plan_ref.n then
        prow.add({ type = "button", name = "hyper_factory_update_plan", caption = "Update to v" .. latest, style = "green_button",
          tags = { factory = id }, tooltip = "Bind the newest version of this plan; machines it no longer uses come out" }).style.minimal_width = 0
      end
    end
    prow.add({ type = "button", name = "hyper_factory_change_plan", caption = picking and "Cancel" or "Change plan", tags = { factory = id } }).style.minimal_width = 0
    prow.add({ type = "button", name = "hyper_factory_unbind", caption = "Unbind", tags = { factory = id },
      tooltip = "Empty the building: its machines, modules and buffered items go to your inventory" }).style.minimal_width = 0
  else
    prow.add({ type = "label", caption = "[img=utility/status_inactive] Empty building: bind a plan from the library", style = "caption_label" })
    local sp0 = prow.add({ type = "empty-widget" })
    sp0.style.horizontally_stretchable = true
    picking = true
  end
  if picking then
    local hint = pc.add({ type = "label", caption = string.format("Plans that fit a %s building (%d fluid inputs and outputs). The machines, modules and beacons a plan lists are taken from your inventory and the input port.",
      size.label:lower(), size.fluids) })
    hint.style.single_line = false
    hint.style.maximal_width = WIDTH - 40
    hint.style.font_color = MUTED
    local sc = pc.add({ type = "scroll-pane", style = "naked_scroll_pane", horizontal_scroll_policy = "never" })
    sc.style.maximal_height = 260
    plan_picker(sc, player, f, id)
  end

  if f.plan then
    -- Status card.
    local summary = frame.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
    summary.style.padding = 8
    summary.style.top_margin = 4
    summary.style.horizontally_stretchable = true
    local status_row = summary.add({ type = "flow", direction = "horizontal" })
    status_row.style.vertical_align = "center"
    status_row.style.horizontally_stretchable = true
    status_row.style.horizontal_spacing = 4
    local status = tostring(f.paused and "paused" or f.status)
    local icon = f.paused and "status_inactive" or (status == "working" and "status_working" or (status == "no power" and "status_not_working" or "status_yellow"))
    local sl = status_row.add({ type = "label", caption = "[img=utility/" .. icon .. "] Status: " .. status })
    sl.style.font = "default-semibold"
    sl.style.single_line = false
    sl.style.maximal_width = WIDTH - 140
    sl.style.font_color = f.paused and MUTED or (status == "working" and OK or WARN)
    local sp = status_row.add({ type = "empty-widget" })
    sp.style.horizontally_stretchable = true
    local pb = status_row.add({ type = "button", name = "hyper_factory_pause", caption = f.paused and "Resume" or "Pause", tags = { factory = id },
      tooltip = "Pause or resume (Shift + P while hovering the factory)", style = f.paused and "green_button" or "button" })
    pb.style.minimal_width = 0
    local line = summary.add({ type = "line", direction = "horizontal" })
    line.style.top_margin, line.style.bottom_margin = 4, 4
    local n = f.target or 1
    local row = summary.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 4
    row.add({ type = "label", caption = string.format("Multiplier: x%d (running x%d)", n, f.multiplier or 0), style = "caption_label",
      tooltip = "How many copies of the plan's machines run here (Shift: steps of 10)" })
    local sp2 = row.add({ type = "empty-widget" })
    sp2.style.horizontally_stretchable = true
    row.add({ type = "button", name = "hyper_factory_mult_down", caption = "-", tags = { factory = id }, style = "mini_button" })
    row.add({ type = "button", name = "hyper_factory_mult_up", caption = "+", tags = { factory = id }, style = "mini_button" })
    summary.add({ type = "label", caption = (f.plan.machine_count or 0) * n .. " machines, " .. (f.plan.beacon_count or 0) * n .. " beacons, " .. #f.plan.steps .. " steps" }).style.font_color = MUTED

    -- Metric cards: copies running against the target, and power draw against the full-speed demand.
    local metrics = frame.add({ type = "flow", direction = "horizontal" })
    metrics.style.horizontal_spacing = 8
    metrics.style.top_margin = 6
    -- Power is shown only when the plan uses electricity or carries power equipment (burner-only and
    -- heat-only plans have nothing to show there).
    local max_w = f.compiled and f.compiled.max_power * 60 or 0
    local has_power = max_w > 0 or (f.plan.power and #f.plan.power > 0)
    local half = has_power and math.floor((WIDTH - 20 - 8) / 2) or (WIDTH - 20)
    local running = f.multiplier or 0
    card(metrics, half, string.format("Copies running %d / %d", running, n), string.format("x%d", running), running / math.max(1, n), OK)
    if has_power then
      local draw = 0
      if f.last and not f.paused then draw = watts(f.last.energy_grid or 0, f.last.dt or 0) + watts((f.last.generated or 0) + (f.last.free_used or 0), f.last.dt or 0) end
      local _, _, pr = card(metrics, half, "Live power", power_text(draw) .. " / " .. power_text(max_w), max_w > 0 and draw / max_w or 0, BLUE)
      pr.tooltip = "Current draw (own generation included) / power at full speed"
    end

    -- Filter tabs, and the unit of the rates on the right.
    local tab = current_tab(player, f)
    if tab == "power" and not has_power then tab = "overview" end
    local tabs = frame.add({ type = "flow", direction = "horizontal" })
    tabs.style.horizontal_spacing = 4
    tabs.style.top_margin = 8
    tabs.style.vertical_align = "center"
    for _, t in ipairs(TABS) do
      if t[1] ~= "power" or has_power then
        local b = tabs.add({ type = "button", name = "hyper_factory_tab_" .. t[1], caption = t[2], tags = { factory = id, tab = t[1] } })
        b.style.minimal_width = 0
        b.toggled = t[1] == tab
      end
    end
    local tsp = tabs.add({ type = "empty-widget" })
    tsp.style.horizontally_stretchable = true
    local unit = rate_unit(player)
    for _, u in ipairs(UNITS) do
      local b = tabs.add({ type = "button", name = "hyper_factory_rate_" .. u[1], caption = u[2], tags = { factory = id, unit = u[1] },
        tooltip = "Show rates " .. u[3]:lower(), style = "mini_button" })
      b.style.minimal_width, b.style.width = 44, 44
      b.toggled = u == unit
    end

    -- Body.
    local deep = frame.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
    deep.style.top_margin = 6
    deep.style.horizontally_stretchable = true
    local body = deep.add({ type = "scroll-pane", name = "hf_body", style = "naked_scroll_pane", horizontal_scroll_policy = "never" })
    body.style.width = WIDTH - 20
    body.style.maximal_height = picking and 200 or 380
    body.style.padding = 6
    if tab == "power" then G.power_section(body, f, id)
    elseif f.compiled and f.state then
      local products, ingredients = net_flows(f)
      if tab == "overview" then
        products_section(body, products, unit, f, id)
        ingredients_section(body, ingredients, unit)
        equipment_section(body, f)
      elseif tab == "products" then products_section(body, products, unit, f, id)
      elseif tab == "ingredients" then ingredients_section(body, ingredients, unit)
      else equipment_section(body, f) end
    else
      body.add({ type = "label", caption = "Not running: " .. tostring(f.status) })
    end
    for _, child in pairs(body.children) do
      if child.type == "label" then child.style.single_line = false; child.style.maximal_width = WIDTH - 50 end
    end
  end

  -- Footer: the port inventories, and taking the missing equipment from the player.
  local footer = frame.add({ type = "flow", direction = "horizontal" })
  footer.style.top_margin = 8
  footer.style.horizontal_spacing = 6
  footer.style.vertical_align = "center"
  footer.style.horizontally_stretchable = true
  footer.add({ type = "button", name = "hyper_factory_open_input", caption = "Input inventory", tags = { factory = id },
    tooltip = "Open the input port to supply machines, modules and items" }).style.minimal_width = 0
  footer.add({ type = "button", name = "hyper_factory_open_output", caption = "Product inventory", tags = { factory = id },
    tooltip = "Open the output port to collect finished products" }).style.minimal_width = 0
  local fsp = footer.add({ type = "empty-widget" })
  fsp.style.horizontally_stretchable = true
  -- Only while the building still lacks equipment; with everything in place the button would just sit greyed out.
  if f.plan then
    footer.add({ type = "button", name = "hyper_factory_take_equipment", caption = "Insert from inventory", tags = { factory = id },
      tooltip = "Move into the input port what the building lacks and what its machines consume (ingredients, fuel such as coal), up to two stacks of each" }).style.minimal_width = 0
  end

  frame.force_auto_center()
  player.opened = frame
end

--- Rebuild the open window (after a state change); does nothing when it is not open.
function G.refresh(player)
  local p = player.gui.screen[NAME]
  if p and p.valid and p.tags.factory then G.open(player, p.tags.factory) end
end

--- After a port inventory was opened from the window: a small bar next to it leads back.
function G.inventory_bar(player, id, entity)
  G.close(player)
  local t = defines.relative_gui_type
  local gui = t.linked_container_gui
  if entity and entity.valid then
    if entity.type == "pipe-to-ground" then gui = t.pipe_to_ground_gui or t.pipe_gui or t.linked_container_gui
    elseif entity.type == "logistic-container" then gui = t.logistic_gui or t.container_gui or gui end
  end
  local frame = player.gui.relative.add({ type = "frame", name = BACK, direction = "vertical", caption = "Hyper Factory",
    anchor = { gui = gui, position = defines.relative_gui_position.right }, tags = { factory = id } })
  frame.add({ type = "button", name = "hyper_factory_back_to_panel", caption = "Back to the factory window", tags = { factory = id } })
end

local function open_port(player, id, which)
  local f = storage.factories[id]
  local port = f and f[which]
  if not (port and port.valid) then return end
  storage.ui_inventory = storage.ui_inventory or {}
  storage.ui_inventory[player.index] = id
  player.opened = port
end

local function say(player, ok, err) if not ok then player.print("Cannot do that: " .. tostring(err)) end end

function G.on_click(event)
  local el = event.element
  if not (el and el.valid) then return end
  local player = game.get_player(event.player_index)
  local name = (el.name:gsub("__%d+$", ""))
  if name == "hyper_factory_open_factory" then
    local id = el.tags.factory   -- read before the overview (and this button) is destroyed
    M.close(player)
    G.open(player, id)
    return
  end
  if M.on_pick(event) or M.on_click(event) then return end
  storage.ui_pick = storage.ui_pick or {}
  if name == "hyper_factory_close" then
    G.close(player)
    if player.opened then player.opened = nil end
  elseif name == "hyper_factory_mult_up" or name == "hyper_factory_mult_down" then
    local id = el.tags.factory
    local f = storage.factories[id]
    if not f then return end
    local step = event.shift and 10 or 1
    local n = (f.target or 1) + (name == "hyper_factory_mult_up" and step or -step)
    say(player, F.set_target(id, math.max(1, n)))
    G.open(player, id)
  elseif name == "hyper_factory_bind" or name == "hyper_factory_update_plan" then
    local id = el.tags.factory
    local f = storage.factories[id]
    if not f then return end
    local pid = name == "hyper_factory_bind" and el.tags.plan or (f.plan_ref and f.plan_ref.id)
    local plan, n = L.plan(player.force, pid)
    if plan then
      local ok, err = F.bind(id, plan, { id = pid, n = n }, player)
      say(player, ok, err)
      if ok then storage.ui_pick[player.index] = nil end
    else
      say(player, false, "that plan is no longer in the library")
    end
    G.open(player, id)
  elseif name == "hyper_factory_change_plan" then
    local id = el.tags.factory
    storage.ui_pick[player.index] = storage.ui_pick[player.index] ~= id and id or nil
    G.open(player, id)
  elseif name == "hyper_factory_unbind" then
    say(player, F.unbind(el.tags.factory, player))
    storage.ui_pick[player.index] = nil
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_take_equipment" then
    local moved = F.take_equipment(el.tags.factory, player)
    if moved == 0 then player.print("You carry nothing this building needs (missing machines, ingredients or fuel).") end
    G.open(player, el.tags.factory)
  elseif name:find("^hyper_factory_tab_") then
    storage.ui_tab = storage.ui_tab or {}
    storage.ui_tab[player.index] = el.tags.tab
    G.open(player, el.tags.factory)
  elseif name:find("^hyper_factory_rate_") then
    storage.ui_rate = storage.ui_rate or {}
    storage.ui_rate[player.index] = el.tags.unit
    G.open(player, el.tags.factory)
  elseif name:find("^hyper_factory_final_") then
    local f = storage.factories[el.tags.factory]
    if f then F.set_final(el.tags.factory, f.final ~= el.tags.key and el.tags.key or nil) end
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_pause" then
    local f = storage.factories[el.tags.factory]
    if f then F.set_paused(el.tags.factory, not f.paused) end
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_export" then
    local f = storage.factories[el.tags.factory]
    if f then F.set_export(el.tags.factory, not F.exporting(f)) end
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_open_management" then
    G.close(player)
    M.open(player, { tab = "factories" })
  elseif name == "hyper_factory_import_fp" then
    -- The import takes a few ticks; when it ends, this building's window comes back with the plan picker.
    local job = M.import_fp(player)
    if job then
      storage.import_from = storage.import_from or {}
      storage.import_from[job] = el.tags.factory
    end
  elseif name == "hyper_factory_open_library" then
    G.close(player)
    M.open(player, { tab = "library" })
  elseif name == "hyper_factory_open_input" then
    open_port(player, el.tags.factory, "input")
  elseif name == "hyper_factory_open_output" then
    open_port(player, el.tags.factory, "output")
  elseif name == "hyper_factory_back_to_panel" then
    G.open(player, el.tags.factory)
  end
end

return G
