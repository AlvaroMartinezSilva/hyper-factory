-- A plan made by hand in the library (no Factory Planner, no built machines): "New empty plan", a burner mining drill
-- on coal and an assembling machine on gears are added with the form (each a new version), bad choices are refused,
-- and a line is removed with its x button. The plan is then bound to an empty building, which takes the two drills
-- the player carries.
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
    check(player.insert({ name = "burner-mining-drill", count = 2 }) == 2, "the player carries 2 drills")
  elseif e.tick == 5 then
    remote.call(HF, "open_management", player.index)
    local o = overview(player)
    check(o, "the overview opened")
    click(player, find_all(o, "hyper_factory_mg_tab")[2])
    o = overview(player)
    check(has_text(o, "The library is empty"), "empty library note: " .. serpent.line(texts(o)))
    click(player, find(o, "hyper_factory_lib_new"))
    check(plan() and #plan().versions == 1, "a new empty plan")
    o = overview(player)
    local form = find(o, "hf_line_form")
    check(form and form["hf_line_machine"] and form["hf_line_recipe"] and form["hf_line_resource"] and form["hf_line_count"] and form["hf_line_fuel"], "the line form")
    -- Add without choosing a machine: refused.
    click(player, find(o, "hyper_factory_lib_line_add"))
    check(#plan().versions == 1, "nothing added without a machine")
    -- A burner drill on coal, count 2, no fuel chosen.
    o = overview(player)
    form = find(o, "hf_line_form")
    -- Before a machine is picked, only the machine field is usable; picking one switches on what it uses.
    check(not form["hf_line_recipe"].enabled and not form["hf_line_resource"].enabled and not form["hf_line_fuel"].enabled,
      "recipe, ore and fuel wait for the machine")
    check(has_text(o, "1. Machine") and has_text(o, "A line is a group of identical machines"), "the form explains itself")
    form["hf_line_machine"].elem_value = "assembling-machine-1"
    remote.call(HF, "gui_elem", form["hf_line_machine"], player.index)
    check(not form["hf_line_resource"].enabled and not form["hf_line_fuel"].enabled, "an assembler: no ore, no fuel")
    -- Recipes are picked from a list of the assembler's researched recipes, like Factory Planner.
    local function listed()
      local out = {}
      for _, b in ipairs(find_all(overview(player), "hf_pick_recipe")) do out[b.tags.recipe] = b end
      return out
    end
    local l = listed()
    check(l["iron-gear-wheel"], "researched gear recipe is listed")
    check(not l["engine-unit"], "engine unit (not researched) is not listed")
    check(not l["iron-plate"], "smelting is not an assembler recipe")
    check(not game.forces.player.recipes["engine-unit"].enabled, "engine unit really is not researched")
    local all = find(overview(player), "hf_recipe_all")
    all.state = true
    remote.call(HF, "gui_checked", all, player.index)
    check(listed()["engine-unit"], "'Show not researched' lists engine unit")
    click(player, listed()["iron-gear-wheel"])
    check(find(overview(player), "hf_line_recipe").elem_value == "iron-gear-wheel", "clicking a listed recipe puts it in the form")
    say("recipe list ok")
    form["hf_line_machine"].elem_value = "burner-mining-drill"
    remote.call(HF, "gui_elem", form["hf_line_machine"], player.index)
    check(not form["hf_line_recipe"].enabled and form["hf_line_resource"].enabled and form["hf_line_fuel"].enabled,
      "a burner drill: ore and fuel")
    form["hf_line_resource"].elem_value = "coal"
    form["hf_line_count"].text = "2"
    click(player, find(o, "hyper_factory_lib_line_add"))
    local p, n = latest()
    check(n == 2 and #p.steps == 1 and p.steps[1].mining == "coal" and p.steps[1].fuel == "coal", "drill line added: " .. serpent.line(p.steps))
    check(has_text(overview(player), "burning"), "the line is listed with its fuel")
    -- A recipe line on an assembling machine.
    o = overview(player)
    form = find(o, "hf_line_form")
    form["hf_line_machine"].elem_value = "assembling-machine-1"
    form["hf_line_recipe"].elem_value = "iron-gear-wheel"
    form["hf_line_count"].text = "1"
    click(player, find(o, "hyper_factory_lib_line_add"))
    p, n = latest()
    check(n == 3 and #p.steps == 2 and p.steps[2].recipe == "iron-gear-wheel", "gear line added")
    -- A crafting machine cannot take a resource: refused, nothing changes.
    o = overview(player)
    form = find(o, "hf_line_form")
    form["hf_line_machine"].elem_value = "assembling-machine-1"
    form["hf_line_recipe"].elem_value = nil
    form["hf_line_resource"].elem_value = "coal"
    click(player, find(o, "hyper_factory_lib_line_add"))
    check(#plan().versions == 3, "a machine without a recipe is refused")
    -- Remove the gear line with its x button (the second one).
    local removes = find_all(overview(player), "hyper_factory_lib_line_remove")
    check(#removes == 2, "an x button per hand-made line")
    click(player, removes[2])
    p, n = latest()
    check(n == 4 and #p.steps == 1, "the gear line was removed")

    -- Edit a line in place: type 5 and press Enter, then - and +; the equipment list follows.
    local function drills_needed(pl)
      for _, c in ipairs(pl.escrow) do if c.name == "burner-mining-drill" then return c.count end end
      return 0
    end
    local field = find(overview(player), "hf_line_n")
    check(field and field.text == "2", "the line's count is editable: " .. tostring(field and field.text))
    field.text = "5"
    remote.call(HF, "gui_confirm", field, player.index)
    p, n = latest()
    check(n == 5 and p.steps[1].count == 5 and drills_needed(p) == 5 and p.machine_count == 5, "typed 5: " .. serpent.line(p.escrow))
    click(player, find(overview(player), "hyper_factory_lib_line_less"))
    p, n = latest()
    check(p.steps[1].count == 4 and drills_needed(p) == 4, "minus one")
    click(player, find(overview(player), "hyper_factory_lib_line_less"))
    click(player, find(overview(player), "hyper_factory_lib_line_less"))
    p, n = latest()
    check(p.steps[1].count == 2 and drills_needed(p) == 2 and n == 8, "back to 2 drills, v8")
    say("line edited in place")

    -- Bind it to the empty building: the drills the player carries go in.
    player.selected = player.surface.find_entity("hyper-factory", { 20.5, 0.5 })
    remote.call(HF, "open_building", player.index)
    local w = panel(player)
    check(w and has_text(w, "v8"), "the building offers the latest version: " .. serpent.line(w and texts(w)))
    click(player, find(w, "hyper_factory_bind"))
    check(info().plan and info().plan_ref.n == 8, "bound to v8")
    check(player.get_item_count("burner-mining-drill") == 0, "the player's drills moved into the building")
    check(info().multiplier == 1, "the two drills are enough: " .. tostring(info().multiplier))
    click(player, find(panel(player), "hyper_factory_pause"))
    check(has_text(panel(player), "Status: paused"), "the panel shows paused")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
