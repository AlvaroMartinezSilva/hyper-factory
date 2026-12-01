-- An empty frame configured through its panel (no Factory Planner, no built machines): the Lines tab is the default,
-- a burner mining drill on coal and an assembling machine on gears are added with the form, a bad choice is refused,
-- and a line is removed with its x button.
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
local function click(player, element) remote.call(HF, "gui_click", element, player.index) end
local function info() return remote.call(HF, "info", storage.id) end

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
    check(player.insert({ name = "burner-mining-drill", count = 2 }) == 2, "the player carries 2 drills")
  elseif e.tick == 5 then
    player.selected = player.surface.find_entity("hyper-factory", { 20.5, 0.5 })
    remote.call(HF, "open_building", player.index)
  elseif e.tick == 7 then
    local p = panel(player)
    check(p, "the panel opened")
    check(has_text(p, "Empty frame"), "empty frame note: " .. serpent.line(texts(p)))
    local form = find(p, "hf_line_form")
    check(form and form["hf_line_machine"] and form["hf_line_recipe"] and form["hf_line_resource"] and form["hf_line_count"] and form["hf_line_fuel"], "the line form")
    check(not find(p, "hyper_factory_pause"), "no pause button on an empty frame")
    -- Add without choosing a machine: refused.
    click(player, find(p, "hyper_factory_line_add"))
    check(info().plan == nil, "nothing added without a machine")
    p = panel(player)   -- every click rebuilds the panel
    form = find(p, "hf_line_form")
    -- A burner drill on coal, count 2, no fuel chosen.
    form["hf_line_machine"].elem_value = "burner-mining-drill"
    form["hf_line_resource"].elem_value = "coal"
    form["hf_line_count"].text = "2"
    click(player, find(p, "hyper_factory_line_add"))
    local plan = info().plan
    check(plan and #plan.steps == 1 and plan.steps[1].mining == "coal" and plan.steps[1].fuel == "coal", "drill line added: " .. serpent.line(plan and plan.steps))
    check(player.get_item_count("burner-mining-drill") == 0, "the player's drills moved into the factory")
    check(info().multiplier == 1, "the two drills in hand are enough: " .. tostring(info().multiplier))
    p = panel(player)
    check(p and has_text(p, "burning"), "the line is listed with its fuel: " .. serpent.line(p and texts(p)))
    check(find(p, "hyper_factory_pause"), "the pause button appears once there is a plan")
    -- A recipe line on an assembling machine; the machine is not carried, so the factory asks for it.
    form = find(p, "hf_line_form")
    form["hf_line_machine"].elem_value = "assembling-machine-1"
    form["hf_line_recipe"].elem_value = "iron-gear-wheel"
    form["hf_line_count"].text = "1"
    click(player, find(p, "hyper_factory_line_add"))
    plan = info().plan
    check(#plan.steps == 2 and plan.steps[2].recipe == "iron-gear-wheel", "gear line added")
    check(info().multiplier == 0 and info().needs, "waits for the assembling machine: " .. tostring(info().multiplier))
    -- A drill cannot take a recipe, a crafting machine cannot take a resource: the form says so, nothing changes.
    p = panel(player)
    form = find(p, "hf_line_form")
    form["hf_line_machine"].elem_value = "assembling-machine-1"
    form["hf_line_recipe"].elem_value = nil
    form["hf_line_resource"].elem_value = "coal"
    click(player, find(p, "hyper_factory_line_add"))
    check(#info().plan.steps == 2, "a machine without a recipe is refused")
    -- Remove the gear line with its x button (the second one).
    p = panel(player)
    local removes = {}
    local function walk(el)
      if el.name == "hyper_factory_line_remove" then removes[#removes + 1] = el end
      for _, c in pairs(el.children) do walk(c) end
    end
    walk(p)
    check(#removes == 2, "an x button per hand-made line")
    click(player, removes[2])
    check(#info().plan.steps == 1 and info().multiplier == 1, "the gear line was removed")
    -- The pause button.
    click(player, find(panel(player), "hyper_factory_pause"))
    check(has_text(panel(player), "Status: paused"), "the panel shows paused")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
