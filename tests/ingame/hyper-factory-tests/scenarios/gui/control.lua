-- The plan library and the building window, driven like a player would. A gear machine is saved as a plan (it stays
-- standing); an empty building is clicked, the plan bound, the machine taken from the player's inventory, the
-- multiplier raised and the second machine inserted from the inventory. In the overview the plan is renamed and gets
-- four solar panels (a new version); the building offers the update and takes it. Medium and large buildings get
-- more ports. Unbinding returns the machines; mining a bound building returns them too and keeps the plan.
-- Clicks go through the mod's real click handler (remote gui_click).
local HF = "hyper-factory"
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
  if el.type == "textfield" then out[#out + 1] = el.text end
  for _, child in pairs(el.children) do texts(child, out) end
  return out
end
local function has_text(el, needle)
  for _, t in ipairs(texts(el)) do if t:find(needle, 1, true) then return true end end
  return false
end
local function panel(player) return player.gui.screen["hyper_factory_panel"] end
local function overview(player) return player.gui.screen["hyper_factory_management"] end
local function click(player, element, shift)
  check(element and element.valid, "clicked element exists")
  remote.call(HF, "gui_click", element, player.index, shift)
end
local function info(id) return remote.call(HF, "info", id or storage.id) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 4); s.force_generate_chunk_requests()
  local m = assert(s.create_entity({ name = "assembling-machine-1", position = { -11.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  local id, errs = remote.call(HF, "save_area", 1, { { -14, -3 }, { -8, 3 } }, "player", "Gears")
  check(id, "save failed: " .. serpent.line(errs))
  check(m.valid, "saving a plan leaves the machine standing")
  storage.plan = id
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e9
end)

script.on_event(defines.events.on_tick, function(e)
  local player = game.players[1]
  if storage.src and storage.src.valid then storage.src.energy = 1e9 end
  if e.tick == 3 then
    player.teleport({ 20.5, 4.5 })
    check(player.insert({ name = "assembling-machine-1", count = 1 }) == 1, "the player carries one machine")
  elseif e.tick == 5 then
    local building = player.surface.find_entity("hyper-factory", { 20.5, 0.5 })
    check(building, "the building exists")
    player.selected = building
    remote.call(HF, "open_building", player.index)
    check(player.opened and player.opened.name == "hyper_factory_panel", "clicking the building opened its window")
    check(info().ports == 2, "a building has one input and one output inventory, got " .. info().ports)
  elseif e.tick == 7 then
    local p = panel(player)
    check(has_text(p, "Empty building"), "empty building note: " .. serpent.line(texts(p)))
    check(has_text(p, "Gears  v1"), "the library plan is offered")
    check(not find(p, "hyper_factory_pause"), "no pause button on an empty building")
    click(player, find(p, "hyper_factory_bind"))
    local i = info()
    check(i.plan and i.plan_ref and i.plan_ref.id == storage.plan and i.plan_ref.n == 1, "plan bound: " .. serpent.line(i.plan_ref))
    check(player.get_item_count("assembling-machine-1") == 0, "the machine moved from the inventory into the building")
    check(i.multiplier == 1, "running x1, got " .. tostring(i.multiplier))
    p = panel(player)
    check(has_text(p, "Plan: Gears v1"), "plan line: " .. serpent.line(texts(p)))
    check(has_text(p, "Status:") and has_text(p, "Multiplier: x1"), "status and multiplier")
    for _, t in ipairs({ "overview", "products", "ingredients", "equipment", "power" }) do
      check(find(p, "hyper_factory_tab_" .. t), "tab " .. t)
    end
    check(has_text(p, "Copies running 1 / 1") and has_text(p, "Live power"), "metric cards")
    -- x2: the second machine is missing until it is inserted from the inventory.
    click(player, find(p, "hyper_factory_mult_up"))
    check(info().target == 2 and info().multiplier == 1 and info().needs, "x2 requested, still x1")
    check(player.insert({ name = "assembling-machine-1", count = 1 }) == 1, "a second machine")
    click(player, find(panel(player), "hyper_factory_take_equipment"))
    check(info().multiplier == 2 and not info().needs, "x2 running after inserting from the inventory")
    -- Equipment tab lists the lines with their machines.
    click(player, find(panel(player), "hyper_factory_tab_equipment"))
    check(has_text(panel(player), "[entity=assembling-machine-1]"), "the equipment tab lists the line's machine")

    -- Overview: the factories tab lists the building, the library tab the plan.
    click(player, find(panel(player), "hyper_factory_open_management"))
    local o = overview(player)
    check(o, "the overview opened")
    check(has_text(o, "Gears v1") and has_text(o, "Small #" .. storage.id), "factories tab row: " .. serpent.line(texts(o)))
    local tabs = find_all(o, "hyper_factory_mg_tab")
    click(player, tabs[2])
    o = overview(player)
    check(has_text(o, "Planned products") and has_text(o, "smallest building: Small"), "plan details: " .. serpent.line(texts(o)))
    -- Rename.
    find(o, "hf_lib_name").text = "Gear line"
    click(player, find(o, "hyper_factory_lib_rename"))
    check(remote.call(HF, "library", "player")[1].name == "Gear line", "renamed")
    -- Four solar panels per copy: a new version.
    o = overview(player)
    local form = find(o, "hf_gen_form")
    form["hf_gen_entity"].elem_value = "solar-panel"
    form["hf_gen_count"].text = "4"
    click(player, find(o, "hyper_factory_lib_gen_add"))
    local lib = remote.call(HF, "library", "player")
    check(#lib[1].versions == 2, "a second version")
    check(info().plan_ref.n == 1 and not info().plan.power, "the building keeps version 1 until updated")
    -- Copy, then delete the copy.
    click(player, find(overview(player), "hyper_factory_lib_copy"))
    check(#remote.call(HF, "library", "player") == 2, "copied")
    click(player, find(overview(player), "hyper_factory_lib_delete"))
    check(#remote.call(HF, "library", "player") == 1, "the copy was deleted")

    -- Back to the building: it offers v2.
    click(player, tabs[1] and find_all(overview(player), "hyper_factory_mg_tab")[1])
    click(player, find(overview(player), "hyper_factory_open_factory"))
    p = panel(player)
    check(p and not overview(player), "the building window replaced the overview")
    check(has_text(p, "Update to v2"), "update offered: " .. serpent.line(texts(p)))
    click(player, find(p, "hyper_factory_update_plan"))
    local i = info()
    check(i.plan_ref.n == 2 and i.plan.power and i.plan.power[1].name == "solar-panel", "updated to v2")
    check(i.target == 2 and i.multiplier == 0 and i.needs, "x2 kept; waits for 8 solar panels: " .. serpent.line(i.needs))
    check(i.escrow[1] and i.escrow[1].name == "assembling-machine-1" and i.escrow[1].count == 2, "machines stay in escrow")
    check(player.insert({ name = "solar-panel", count = 8 }) == 8, "panels")
    click(player, find(panel(player), "hyper_factory_take_equipment"))
    check(info().multiplier == 2, "x2 with the panels")

    -- Unbind: everything back to the player, the building is empty again.
    click(player, find(panel(player), "hyper_factory_unbind"))
    check(not info().plan and #info().escrow == 0, "unbound")
    check(player.get_item_count("assembling-machine-1") == 2 and player.get_item_count("solar-panel") == 8, "machines and panels returned")
    check(has_text(panel(player), "Empty building"), "the window shows the empty building")
    say("panel checks done")

    -- Medium and large buildings are bigger but also have just the two item inventories.
    local med = remote.call(HF, "place", 1, { 40.5, 0.5 }, "player", nil, "hyper-factory-medium")
    local big = remote.call(HF, "place", 1, { 60.5, 0.5 }, "player", nil, "hyper-factory-large")
    check(info(med).ports == 2 and info(big).ports == 2, "ports: medium " .. info(med).ports .. ", large " .. info(big).ports)
    check(info(med).size == "hyper-factory-medium", "medium size")
    local ok, err = remote.call(HF, "bind", med, storage.plan, player.index)
    check(ok, "bind on the medium building: " .. tostring(err))
    check(info(med).multiplier == 1, "the medium building took one machine and four panels from the player")

    -- Mining a bound building returns its machines; the plan stays in the library.
    local before = player.get_item_count("assembling-machine-1")
    local ent = player.surface.find_entity("hyper-factory-medium", { 40.5, 0.5 })
    check(player.mine_entity(ent, true), "mined")
    check(player.get_item_count("assembling-machine-1") == before + 1, "machine returned on mining")
    check(player.get_item_count("hyper-factory-medium") == 1, "the empty building item")
    check(#remote.call(HF, "library", "player") == 1, "the plan is still in the library")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
