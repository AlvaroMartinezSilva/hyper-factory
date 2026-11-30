-- Small panel shown next to a port's inventory: status, steps, rates and the unpack button.
local C = require("scripts.compiler")
local F = require("scripts.factory")

local G = {}
local NAME = "hyper_factory_panel"

local function per_minute(n, ticks) return ticks > 0 and n * 3600 / ticks or 0 end

local function item_label(key, n)
  local name, quality = C.split(key)
  if quality == "fluid" then return string.format("[fluid=%s]%.0f", name, n) end
  return "[item=" .. name .. "]" .. n
end

-- The panel sits next to whichever port was opened: an item port (linked container) or a fluid port.
local function anchor_for(entity)
  local t = defines.relative_gui_type
  if entity and entity.valid and entity.type == "pipe-to-ground" then
    return t.pipe_to_ground_gui or t.pipe_gui or t.linked_container_gui
  end
  return t.linked_container_gui
end

function G.close(player)
  local old = player.gui.relative[NAME]
  if old then old.destroy() end
end

function G.open(player, id, entity)
  G.close(player)
  local f = storage.factories[id]
  if not f then return end
  local frame = player.gui.relative.add({
    type = "frame", name = NAME, direction = "vertical", caption = "Hyper Factory",
    anchor = { gui = anchor_for(entity), position = defines.relative_gui_position.right },
    tags = { factory = id },
  })
  frame.style.maximal_width = 420
  frame.add({ type = "label", caption = "Status: " .. tostring(f.status) })
  if f.plan then
    frame.add({ type = "label", caption = f.plan.machine_count .. " machines, " .. f.plan.beacon_count .. " beacons, " .. #f.plan.steps .. " steps" })
    if f.compiled then
      frame.add({ type = "label", caption = string.format("Power: %.2f MW at full speed", f.compiled.max_power * 60 / 1e6) })
      local flow = frame.add({ type = "scroll-pane", direction = "vertical" })
      flow.style.maximal_height = 300
      for i, st in ipairs(f.compiled.steps) do
        local s = f.plan.steps[i]
        local line = string.format("[recipe=%s] x%d  %.2f/min", st.recipe, s.count, st.rate * 3600)
        flow.add({ type = "label", caption = line })
      end
      local buf = {}
      for k, n in pairs(f.state.pool) do buf[#buf + 1] = item_label(k, n) end
      if #buf > 0 then
        table.sort(buf)
        frame.add({ type = "label", caption = "Buffered: " .. table.concat(buf, " ") })
      end
      local pend = {}
      for k, n in pairs(f.state.pending) do pend[#pend + 1] = item_label(k, n) end
      local ports = {}
      for k in pairs(f.fluid_in or {}) do ports[#ports + 1] = "in " .. item_label(k, 0):gsub("0$", "") end
      for k in pairs(f.fluid_out or {}) do ports[#ports + 1] = "out " .. item_label(k, 0):gsub("0$", "") end
      if #ports > 0 then
        table.sort(ports)
        frame.add({ type = "label", caption = "Fluid ports: " .. table.concat(ports, "  ") })
      end
      if #pend > 0 then
        table.sort(pend)
        frame.add({ type = "label", caption = "Waiting for output space: " .. table.concat(pend, " ") })
      end
    end
  else
    frame.add({ type = "label", caption = "Empty frame. Use the factory compressor shortcut on built machines." })
  end
  frame.add({ type = "button", name = "hyper_factory_unpack", caption = "Unpack (return machines and items)", tags = { factory = id } })
end

function G.on_click(event)
  local el = event.element
  if not (el and el.valid and el.name == "hyper_factory_unpack") then return end
  local player = game.get_player(event.player_index)
  local id = el.tags.factory
  G.close(player)
  if player.opened then player.opened = nil end
  if F.unpack(id, player) then player.print("Hyper Factory unpacked.") end
end

return G
