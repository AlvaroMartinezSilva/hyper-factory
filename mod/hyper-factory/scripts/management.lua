-- Management center: one window with every factory of the player's force, its state and pause / resume buttons.
-- Opened with CONTROL + SHIFT + F or from a factory's panel.
local C = require("scripts.compiler")
local F = require("scripts.factory")

local M = {}
local NAME = "hyper_factory_management"

local function lines_of(entry)
  if not entry.plan then return "Empty frame" end
  local parts = {}
  for _, s in ipairs(entry.plan.steps) do parts[#parts + 1] = s.count * math.max(1, entry.multiplier or 1) .. "x " .. C.step_tag(s) end
  for _, g in ipairs(entry.plan.power or {}) do parts[#parts + 1] = g.count .. "x [entity=" .. g.name .. "]" end
  return table.concat(parts, " ")
end

function M.close(player)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
end

function M.open(player)
  M.close(player)
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  frame.auto_center = true
  frame.style.maximal_width = 900
  local bar = frame.add({ type = "flow", direction = "horizontal" })
  bar.drag_target = frame
  bar.style.horizontal_spacing = 8
  local title = bar.add({ type = "label", caption = "Hyper Factory management center", style = "frame_title" })
  title.ignored_by_interaction = true
  local filler = bar.add({ type = "empty-widget", style = "draggable_space_header" })
  filler.style.horizontally_stretchable = true
  filler.style.height = 24
  filler.style.right_margin = 4
  filler.ignored_by_interaction = true
  bar.add({ type = "sprite-button", name = "hyper_factory_mg_close", style = "frame_action_button", sprite = "utility/close",
           tooltip = "Close" })

  local list = F.list(player.force)
  local running, paused = 0, 0
  for _, e in ipairs(list) do if e.paused then paused = paused + 1 else running = running + 1 end end
  local head = frame.add({ type = "flow", direction = "horizontal" })
  head.style.vertical_align = "center"
  head.add({ type = "label", caption = string.format("%d factories: %d running, %d paused", #list, running, paused) })
  head.add({ type = "button", name = "hyper_factory_mg_pause_all", caption = "Pause all", style = "mini_button" })
  head.add({ type = "button", name = "hyper_factory_mg_resume_all", caption = "Resume all", style = "mini_button" })

  local scroll = frame.add({ type = "scroll-pane", direction = "vertical" })
  scroll.style.maximal_height = 500
  scroll.style.minimal_width = 560
  if #list == 0 then scroll.add({ type = "label", caption = "No factories yet." }) end
  for _, e in ipairs(list) do
    local pos = e.entity.position
    local row = scroll.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    local state = row.add({ type = "label", caption = e.paused and "[color=yellow]paused[/color]" or tostring(e.status or "?") })
    state.style.width = 150
    local where = row.add({ type = "label", caption = string.format("[gps=%d,%d,%s]", pos.x, pos.y, e.entity.surface.name) })
    where.style.width = 130
    local what = row.add({ type = "label", caption = lines_of(e) })
    what.style.single_line = false
    what.style.maximal_width = 420
    what.style.horizontally_stretchable = true
    row.add({ type = "button", name = "hyper_factory_mg_toggle", caption = e.paused and "Resume" or "Pause",
             style = "mini_button", tags = { factory = e.id } })
  end
end

--- Handle a click. Returns true when the element belonged to this window.
function M.on_click(event)
  local el = event.element
  local name = el and el.valid and el.name
  if not (name and name:find("^hyper_factory_mg_")) then return false end
  local player = game.get_player(event.player_index)
  if name == "hyper_factory_mg_close" then M.close(player) return true end
  if name == "hyper_factory_mg_toggle" then
    local f = storage.factories[el.tags.factory]
    if f then F.set_paused(el.tags.factory, not f.paused) end
  else
    local pause = name == "hyper_factory_mg_pause_all"
    for _, e in ipairs(F.list(player.force)) do F.set_paused(e.id, pause) end
  end
  M.open(player)
  return true
end

return M
