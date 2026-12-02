-- Offshore pumps in a hand-made plan: the pump is added with the line form (the fluid it pumps from the tile is chosen), becomes a
-- fluid-producing step with the pumping speed, its equipment list is the pump item, and the building runs it.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function find(el, name)
  if el.name:gsub("__%d+$", "") == name then return el end
  for _, child in pairs(el.children) do
    local r = find(child, name)
    if r then return r end
  end
end
local function find_all(el, name, out)
  out = out or {}
  if el.name:gsub("__%d+$", "") == name then out[#out + 1] = el end
  for _, child in pairs(el.children) do find_all(child, name, out) end
  return out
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
local function overview(player) return player.gui.screen["hyper_factory_management"] end
local function panel(player) return player.gui.screen["hyper_factory_panel"] end
local function click(player, element) remote.call(HF, "gui_click", element, player.index) end
local function info() return remote.call(HF, "info", storage.id) end
local function plan() return remote.call(HF, "library", "player")[1] end
local function latest() local p = plan(); return p.versions[#p.versions].plan, #p.versions end


script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
end)

script.on_event(defines.events.on_tick, function(e)
  local player = game.players[1]
  if e.tick == 3 then
    player.teleport({ 20.5, 4.5 })
    check(player.insert({ name = "offshore-pump", count = 3 }) == 3, "the player carries 3 pumps")
  elseif e.tick == 5 then
    remote.call(HF, "open_management", player.index)
    local o = overview(player)
    click(player, find_all(o, "hyper_factory_mg_tab")[2])
    o = overview(player)
    click(player, find(o, "hyper_factory_lib_new"))
    o = overview(player)
    local form = find(o, "hf_line_form")
    check(form and form["hf_line_fluid"], "the form has a fluid field")
    form["hf_line_machine"].elem_value = "offshore-pump"
    remote.call(HF, "gui_elem", form["hf_line_machine"], player.index)
    check(not form["hf_line_recipe"].enabled and not form["hf_line_resource"].enabled, "a pump: no recipe, no ore")
    -- The vanilla pump has no fixed fluid (it pumps the fluid tile it stands on): the form asks which one.
    check(form["hf_line_fluid"].enabled, "a pump on fluid tiles asks for the fluid")
    click(player, find(o, "hyper_factory_lib_line_add"))
    check(#plan().versions == 1, "no fluid chosen: refused")
    o = overview(player)
    form = find(o, "hf_line_form")
    form["hf_line_machine"].elem_value = "offshore-pump"
    remote.call(HF, "gui_elem", form["hf_line_machine"], player.index)
    form["hf_line_fluid"].elem_value = "water"
    form["hf_line_count"].text = "3"
    click(player, find(o, "hyper_factory_lib_line_add"))
    local p, n = latest()
    local st = p.steps[1]
    check(n == 2 and #p.steps == 1 and st and st.pumping == "water" and st.count == 3, "pump line added: " .. serpent.line(p.steps))
    local proto = prototypes.entity["offshore-pump"]
    check(math.abs(st.speed - 3 * proto.get_pumping_speed()) < 1e-6, "speed is 3 pumps: " .. tostring(st.speed))
    local have = 0
    for _, c in ipairs(p.escrow) do if c.name == "offshore-pump" then have = c.count end end
    check(have == 3, "the equipment list holds 3 pumps: " .. serpent.line(p.escrow))
    check(has_text(overview(player), "water"), "the line is listed")
    say("pump line added")
    player.selected = player.surface.find_entity("hyper-factory", { 20.5, 0.5 })
    remote.call(HF, "open_building", player.index)
    click(player, find(panel(player), "hyper_factory_bind"))
    check(info().plan and info().plan_ref.n == 2, "bound to v2")
    check(player.get_item_count("offshore-pump") == 0, "the player's pumps moved into the building")
    check(info().multiplier == 1, "three pumps are enough: " .. tostring(info().multiplier))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
