-- The factory window, laid out like the original Super Factory information panel: a centred window with a title
-- bar, a status card (pause, multiplier), progress and power cards, filter tabs (All, Products, Ingredients,
-- Equipment, Lines, Power), item tables with icons, and a footer with the port inventories and Unpack.
local C = require("scripts.compiler")
local F = require("scripts.factory")
local P = require("scripts.power")
local M = require("scripts.management")

local G = {}
local NAME = "hyper_factory_panel"
local BACK = "hyper_factory_back"
local WIDTH = 580
local TABS = {
  { "overview", "All" }, { "products", "Products" }, { "ingredients", "Ingredients" },
  { "equipment", "Equipment" }, { "lines", "Lines" }, { "power", "Power" },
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
  if not valid then tab = f.plan and "overview" or "lines" end
  if not f.plan then tab = "lines" end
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

-- Net flow of the whole plan per minute: what leaves the factory (products) and what it must be fed (ingredients).
local function net_flows(f)
  local prod, cons = {}, {}
  for _, st in ipairs(f.compiled.steps) do
    for _, p in ipairs(st.products) do prod[p.key] = (prod[p.key] or 0) + st.rate * 3600 * p.expected end
    for _, i in ipairs(st.ingredients) do cons[i.key] = (cons[i.key] or 0) + st.rate * 3600 * i.amount end
  end
  local products, ingredients = {}, {}
  local keys = {}
  for k in pairs(prod) do keys[k] = true end
  for k in pairs(cons) do keys[k] = true end
  for k in pairs(keys) do
    if k ~= C.HEAT then
      local net = (prod[k] or 0) - (cons[k] or 0)
      local stock = (f.state.pool[k] or 0)
      if net > 1e-6 then products[#products + 1] = { key = k, rate = net, stock = stock, pending = f.state.pending[k] or 0 }
      elseif net < -1e-6 then ingredients[#ingredients + 1] = { key = k, rate = -net, stock = stock } end
    end
  end
  table.sort(products, function(a, b) return a.key < b.key end)
  table.sort(ingredients, function(a, b) return a.key < b.key end)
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

local function table_of(body, heading, headers)
  local h = body.add({ type = "label", caption = heading, style = "caption_label" })
  h.style.top_margin = 8
  local t = body.add({ type = "table", column_count = #headers, draw_horizontal_lines = true })
  t.style.horizontal_spacing = 10
  t.style.vertical_spacing = 2
  for i, caption in ipairs(headers) do
    local l = t.add({ type = "label", caption = caption })
    l.style.font = "default-semibold"
    l.style.font_color = { r = 0.88, g = 0.88, b = 0.84 }
    if i == 1 then l.style.width = 280 else l.style.minimal_width, l.style.maximal_width = 96, 96; l.style.horizontal_align = "right" end
  end
  return t
end

local function products_section(body, rows)
  if #rows == 0 then body.add({ type = "label", caption = "No entries in this category." }).style.font_color = MUTED return end
  local t = table_of(body, "Products and byproducts (" .. #rows .. ")", { "Name", "Per minute", "In stock" })
  for _, r in ipairs(rows) do
    local sprite, quality, name = describe_key(r.key)
    icon_cell(t, sprite, quality, name, 280)
    number_cell(t, compact(r.rate))
    number_cell(t, compact(r.stock + r.pending), r.pending > 0 and WARN or nil).tooltip =
      r.pending > 0 and ("Waiting for output space: " .. compact(r.pending)) or nil
  end
end

local function ingredients_section(body, rows)
  if #rows == 0 then body.add({ type = "label", caption = "No entries in this category." }).style.font_color = MUTED return end
  local t = table_of(body, "Ingredients (" .. #rows .. ")", { "Name", "Need per minute", "Buffered" })
  for _, r in ipairs(rows) do
    local sprite, quality, name = describe_key(r.key)
    icon_cell(t, sprite, quality, name, 280)
    number_cell(t, compact(r.rate))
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
end

-- Power equipment: what the plan carries, what it made in the last update, and a form to add more.
function G.power_section(frame, f, id)
  frame.add({ type = "label", caption = "Power equipment (per copy of the plan)", style = "caption_label" })
  local pw = f.compiled and f.compiled.power
  for i, spec in ipairs(f.plan.power or {}) do
    local row = frame.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    row.add({ type = "label", caption = P.label(spec) })
    row.add({ type = "button", name = "hyper_factory_gen_remove", caption = "x", style = "mini_button", tags = { factory = id, index = i } })
  end
  if not (f.plan.power and #f.plan.power > 0) then
    frame.add({ type = "label", caption = "None. The factory takes all its power from the grid." })
  end
  local last = f.last
  if pw and last then
    local grid = watts(last.energy_grid or 0, last.dt)
    local made = watts((last.generated or 0) + (last.free_used or 0) + (last.reserve_used or 0), last.dt)
    frame.add({ type = "label", caption = string.format("Last update: own power %.2f MW, from the grid %.2f MW, reserve %.1f MJ, lost %.2f MW",
      made / 1e6, grid / 1e6, (f.state.reserve or 0) / 1e6, watts(last.energy_lost or 0, last.dt) / 1e6) })
  end
  local form = frame.add({ type = "flow", direction = "horizontal", name = "hf_gen_form" })
  form.style.vertical_align = "center"
  form.add({ type = "choose-elem-button", name = "hf_gen_entity", elem_type = "entity",
    elem_filters = { { filter = "type", type = P.TYPE_LIST } }, tooltip = "Solar panel, wind turbine, accumulator, boiler, turbine or burner generator" })
  form.add({ type = "textfield", name = "hf_gen_count", text = "1", numeric = true, allow_decimal = false, allow_negative = false })
  form.children[2].style.width = 60
  form.add({ type = "choose-elem-button", name = "hf_gen_fuel", elem_type = "signal", tooltip = "Fuel (boilers, burner generators, gas turbines)" })
  form.add({ type = "button", name = "hyper_factory_gen_add", caption = "Add", tags = { factory = id } })
end

-- Lines tab: the lines made by hand, and a form to add one (machine + recipe or resource + count + fuel).
local function lines_section(frame, f, id)
  frame.add({ type = "label", caption = "Machines are taken from your inventory or the input port.", style = "caption_label" })
  if f.plan then
    for i, s in ipairs(f.plan.steps) do
      local row = frame.add({ type = "flow", direction = "horizontal" })
      row.style.vertical_align = "center"
      local what = (s.spec and (s.spec.count .. "x [entity=" .. s.spec.machine .. "] ") or (s.count .. "x ")) .. C.step_tag(s)
      row.add({ type = "label", caption = what .. (s.fuel and (" burning [item=" .. s.fuel .. "]") or "") })
      if s.spec then
        row.add({ type = "button", name = "hyper_factory_line_remove", caption = "x", style = "mini_button", tags = { factory = id, index = i } })
      end
    end
  end
  if not (f.plan and #f.plan.steps > 0) then
    frame.add({ type = "label", caption = "No lines yet. Add a machine with its recipe, or a mining drill with its resource." })
  end
  frame.add({ type = "line" })
  frame.add({ type = "label", caption = "Add a line", style = "caption_label" })
  local form = frame.add({ type = "flow", direction = "horizontal", name = "hf_line_form" })
  form.style.vertical_align = "center"
  form.add({ type = "choose-elem-button", name = "hf_line_machine", elem_type = "entity",
    elem_filters = { { filter = "type", type = { "assembling-machine", "furnace", "mining-drill" } }, { filter = "hidden", invert = true, mode = "and" } },
    tooltip = "Machine: crafting machine, furnace or mining drill" })
  form.add({ type = "choose-elem-button", name = "hf_line_recipe", elem_type = "recipe", tooltip = "Recipe (crafting machines and furnaces)" })
  form.add({ type = "choose-elem-button", name = "hf_line_resource", elem_type = "entity",
    elem_filters = { { filter = "type", type = "resource" } }, tooltip = "Resource (mining drills)" })
  local count = form.add({ type = "textfield", name = "hf_line_count", text = "1", numeric = true, allow_decimal = false, allow_negative = false })
  count.style.width = 60
  form.add({ type = "choose-elem-button", name = "hf_line_fuel", elem_type = "item",
    elem_filters = { { filter = "fuel" } }, tooltip = "Fuel for burner machines (empty: coal, else the first allowed fuel)" })
  form.add({ type = "button", name = "hyper_factory_line_add", caption = "Add", tags = { factory = id } })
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

function G.close(player)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local back = player.gui.relative[BACK]
  if back then back.destroy() end
end

function G.open(player, id)
  G.close(player)
  local f = storage.factories[id]
  if not f then return end
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical", tags = { factory = id } })
  frame.auto_center = true
  frame.style.width = WIDTH
  frame.style.padding = 10

  -- Title bar: title, drag area, management center, close.
  local bar = frame.add({ type = "flow", direction = "horizontal" })
  bar.style.vertical_align = "center"
  bar.style.horizontally_stretchable = true
  bar.add({ type = "label", caption = "Hyper Factory · #" .. id, style = "frame_title", ignored_by_interaction = true })
  local drag = bar.add({ type = "empty-widget", style = "draggable_space_header" })
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = frame
  local mg = bar.add({ type = "button", name = "hyper_factory_open_management", caption = "Management center", tags = { factory = id },
    tooltip = "All factories (Ctrl + Shift + F)" })
  mg.style.minimal_width = 0
  local x = bar.add({ type = "sprite-button", name = "hyper_factory_close", sprite = "utility/close", style = "frame_action_button", tooltip = "Close" })
  x.style.left_margin = 4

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
  sl.style.font_color = f.paused and MUTED or (status == "working" and OK or WARN)
  local sp = status_row.add({ type = "empty-widget" })
  sp.style.horizontally_stretchable = true
  if f.plan then
    local pb = status_row.add({ type = "button", name = "hyper_factory_pause", caption = f.paused and "Resume" or "Pause", tags = { factory = id },
      tooltip = "Pause or resume (Shift + P while hovering the factory)", style = f.paused and "green_button" or "button" })
    pb.style.minimal_width = 0
  end
  if f.plan then
    local line = summary.add({ type = "line", direction = "horizontal" })
    line.style.top_margin, line.style.bottom_margin = 4, 4
    local n = f.target or 1
    local row = summary.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 4
    row.add({ type = "label", caption = string.format("Multiplier: x%d (running x%d)", n, f.multiplier or 1), style = "caption_label" })
    local sp2 = row.add({ type = "empty-widget" })
    sp2.style.horizontally_stretchable = true
    row.add({ type = "button", name = "hyper_factory_mult_down", caption = "-", tags = { factory = id }, style = "mini_button" })
    row.add({ type = "button", name = "hyper_factory_mult_up", caption = "+", tags = { factory = id }, style = "mini_button" })
    summary.add({ type = "label", caption = f.plan.machine_count * n .. " machines, " .. f.plan.beacon_count * n .. " beacons, " .. #f.plan.steps .. " steps" }).style.font_color = MUTED

    -- Metric cards: copies running against the target, and power draw against the full-speed demand.
    local metrics = frame.add({ type = "flow", direction = "horizontal" })
    metrics.style.horizontal_spacing = 8
    metrics.style.top_margin = 6
    local half = math.floor((WIDTH - 20 - 8) / 2)
    local running = f.multiplier or 1
    card(metrics, half, string.format("Copies running %d / %d", running, n), string.format("x%d", running), running / math.max(1, n), OK)
    local max_w = f.compiled and f.compiled.max_power * 60 or 0
    local draw = 0
    if f.last and not f.paused then draw = watts(f.last.energy_grid or 0, f.last.dt or 0) + watts((f.last.generated or 0) + (f.last.free_used or 0), f.last.dt or 0) end
    local _, _, pr = card(metrics, half, "Live power", power_text(draw) .. " / " .. power_text(max_w), max_w > 0 and draw / max_w or 0, BLUE)
    pr.tooltip = "Current draw (own generation included) / power at full speed"
  end

  -- Filter tabs.
  local tab = current_tab(player, f)
  local tabs = frame.add({ type = "flow", direction = "horizontal" })
  tabs.style.horizontal_spacing = 4
  tabs.style.top_margin = 8
  for _, t in ipairs(TABS) do
    if f.plan or t[1] == "lines" then
      local b = tabs.add({ type = "button", name = "hyper_factory_tab_" .. t[1], caption = t[2], tags = { factory = id, tab = t[1] } })
      b.style.minimal_width = 0
      b.toggled = t[1] == tab
    end
  end

  -- Body.
  local deep = frame.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  deep.style.top_margin = 6
  deep.style.horizontally_stretchable = true
  local body = deep.add({ type = "scroll-pane", name = "hf_body", style = "naked_scroll_pane", horizontal_scroll_policy = "never" })
  body.style.width = WIDTH - 20
  body.style.maximal_height = 380
  body.style.padding = 6
  if tab == "power" and f.plan then G.power_section(body, f, id)
  elseif tab == "lines" or not f.plan then
    if not f.plan then
      body.add({ type = "label", caption = "Empty frame. Add lines here, or use the factory compressor shortcut on built machines, or import from Factory Planner." })
    end
    lines_section(body, f, id)
  elseif f.compiled then
    local products, ingredients = net_flows(f)
    if tab == "overview" then
      products_section(body, products)
      ingredients_section(body, ingredients)
      equipment_section(body, f)
    elseif tab == "products" then products_section(body, products)
    elseif tab == "ingredients" then ingredients_section(body, ingredients)
    else equipment_section(body, f) end
  else
    body.add({ type = "label", caption = "Not running yet: " .. tostring(f.status) })
  end
  for _, child in pairs(body.children) do
    if child.type == "label" then child.style.single_line = false; child.style.maximal_width = WIDTH - 50 end
  end

  -- Footer: the port inventories and unpack.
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
  footer.add({ type = "button", name = "hyper_factory_unpack", caption = "Unpack (return machines and items)", tags = { factory = id } }).style.minimal_width = 0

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
  local gui = (entity and entity.valid and entity.type == "pipe-to-ground") and (t.pipe_to_ground_gui or t.pipe_gui or t.linked_container_gui) or t.linked_container_gui
  local frame = player.gui.relative.add({ type = "frame", name = BACK, direction = "vertical", caption = "Hyper Factory",
    anchor = { gui = gui, position = defines.relative_gui_position.right }, tags = { factory = id } })
  frame.add({ type = "button", name = "hyper_factory_back_to_panel", caption = "Back to the factory window", tags = { factory = id } })
end

local function add_line(player, el, id)
  local form = el.parent
  local machine = form["hf_line_machine"].elem_value
  if not machine then player.print("Choose the machine first.") return end
  local spec = { machine = machine, count = tonumber(form["hf_line_count"].text) or 0,
                 recipe = form["hf_line_recipe"].elem_value, resource = form["hf_line_resource"].elem_value,
                 fuel = form["hf_line_fuel"].elem_value }
  local ok, err = F.add_lines(id, { spec }, player)
  if not ok then player.print("Cannot add it: " .. tostring(err)) end
end

local function open_port(player, id, which)
  local f = storage.factories[id]
  local port = f and f[which]
  if not (port and port.valid) then return end
  storage.ui_inventory = storage.ui_inventory or {}
  storage.ui_inventory[player.index] = id
  player.opened = port
end

function G.on_click(event)
  local el = event.element
  if not (el and el.valid) then return end
  if M.on_click(event) then return end
  local player = game.get_player(event.player_index)
  local name = el.name
  if name == "hyper_factory_close" then
    G.close(player)
    if player.opened then player.opened = nil end
  elseif name == "hyper_factory_mult_up" or name == "hyper_factory_mult_down" then
    local id = el.tags.factory
    local f = storage.factories[id]
    if not f then return end
    local step = event.shift and 10 or 1
    local n = (f.target or 1) + (name == "hyper_factory_mult_up" and step or -step)
    local ok, err = F.set_target(id, math.max(1, n))
    if not ok then player.print(err) end
    G.open(player, id)
  elseif name == "hyper_factory_gen_add" or name == "hyper_factory_gen_remove" then
    local id = el.tags.factory
    if name == "hyper_factory_gen_remove" then
      local ok, err = F.remove_power(id, el.tags.index)
      if not ok then player.print("Cannot remove it: " .. tostring(err)) end
    else
      local form = el.parent
      local entity = form["hf_gen_entity"].elem_value
      if not entity then player.print("Choose the equipment to add first.") return end
      local fuel = form["hf_gen_fuel"].elem_value
      local spec = { name = entity, count = tonumber(form["hf_gen_count"].text) or 1 }
      if fuel then
        if fuel.type == "fluid" then spec.fuel_fluid = fuel.name else spec.fuel = fuel.name end
      end
      local ok, err = F.add_power(id, spec, player)
      if not ok then player.print("Cannot add it: " .. tostring(err)) end
    end
    G.open(player, id)
  elseif name:find("^hyper_factory_tab_") then
    storage.ui_tab = storage.ui_tab or {}
    storage.ui_tab[player.index] = el.tags.tab
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_line_add" then
    storage.ui_tab = storage.ui_tab or {}
    storage.ui_tab[player.index] = "lines"
    add_line(player, el, el.tags.factory)
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_line_remove" then
    local ok, err = F.remove_line(el.tags.factory, el.tags.index)
    if not ok then player.print("Cannot remove it: " .. tostring(err)) end
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_pause" then
    local f = storage.factories[el.tags.factory]
    if f then F.set_paused(el.tags.factory, not f.paused) end
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_open_management" then
    M.open(player)
  elseif name == "hyper_factory_open_input" then
    open_port(player, el.tags.factory, "input")
  elseif name == "hyper_factory_open_output" then
    open_port(player, el.tags.factory, "output")
  elseif name == "hyper_factory_back_to_panel" then
    G.open(player, el.tags.factory)
  elseif name == "hyper_factory_unpack" then
    local id = el.tags.factory
    G.close(player)
    if player.opened then player.opened = nil end
    if F.unpack(id, player) then player.print("Hyper Factory unpacked.") end
  end
end

return G
