-- The factory panel, driven like a player would: open the input port, read what the panel shows, fill the "Power
-- equipment" form and press Add / x / + / Unpack. Clicks go through the mod's real click handler (remote gui_click).
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end

local function find(el, name)
  if el.name == name then return el end
  for _, child in pairs(el.children) do
    local r = find(child, name)
    if r then return r end
  end
end
local function texts(el, out)
  out = out or {}
  if el.caption and type(el.caption) == "string" then out[#out + 1] = el.caption end
  for _, child in pairs(el.children) do texts(child, out) end
  return out
end
local function has_text(el, needle)
  for _, t in ipairs(texts(el)) do if t:find(needle, 1, true) then return true end end
  return false
end
local function panel(player) return player.gui.screen["hyper_factory_panel"] end
local function click(player, element, shift) remote.call(HF, "gui_click", element, player.index, shift) end
local function info() return remote.call(HF, "info", storage.id) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  local m = assert(s.create_entity({ name = "assembling-machine-1", position = { -11.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  local tags, errs = remote.call(HF, "compress_area", 1, { { -14, -3 }, { -8, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e9
end)

-- Graphical run (not --run-test): the offsets count from the tick the player appeared.
local first
script.on_event(defines.events.on_tick, function(e)
  local player = game.players[1]
  if not (player and player.character) then return end
  first = first or e.tick
  local t = e.tick - first
  if t == 3 then
    player.teleport({ 20.5, 4.5 })
  elseif t == 6 then
    player.opened = info().input
  elseif t == 10 then
    -- A second plan in the library, so the picker and the library list have rows.
    local s = player.surface
    local m = s.create_entity({ name = "assembling-machine-2", position = { -11.5, 10.5 }, force = "player" })
    m.set_recipe("copper-cable")
    remote.call(HF, "save_area", 1, { { -14, 7 }, { -8, 13 } }, "player", "Copper cable")
    storage.ui = true
    click(player, find(panel(player), "hyper_factory_tab_equipment"))
    click(player, find(panel(player), "hyper_factory_change_plan"))
  elseif t == 30 then
    game.take_screenshot({ player = player, show_gui = true, show_entity_info = true, path = "hf_gui.png", resolution = { 2800, 1200 }, zoom = 1, force_render = true })
    say("screenshot requested")
  elseif t == 40 then
    game.take_screenshot({ surface = player.surface, position = { 20.5, 0.5 }, show_gui = false, path = "hf_world.png", resolution = { 1200, 900 }, zoom = 1.5, force_render = true })
  elseif t == 45 then
    remote.call(HF, "open_management", player.index)
    local o = player.gui.screen["hyper_factory_management"]
    local tab
    for _, c in pairs(o.children) do
      for _, b in pairs(c.children) do
        if b.name == "hyper_factory_mg_tab__2" then tab = b end
      end
    end
    click(player, tab)   -- after the loop: the click rebuilds the window
  elseif t == 60 then
    game.take_screenshot({ player = player, show_gui = true, path = "hf_library.png", resolution = { 2800, 1200 }, zoom = 1, force_render = true })
    say("screenshot requested")
  end
end)
