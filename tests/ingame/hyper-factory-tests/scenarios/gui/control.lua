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

script.on_event(defines.events.on_tick, function(e)
  local player = game.players[1]
  if e.tick == 3 then
    player.teleport({ 20.5, 4.5 })      -- within reach of the factory, as a player at the machine would be
    check(player.insert({ name = "solar-panel", count = 4 }) == 4, "the player carries 4 panels")
  elseif e.tick == 5 then
    -- Clicking the building itself opens the panel (the mod's "open-gui" custom input, with the player hovering it).
    local building = player.surface.find_entity("hyper-factory", { 20.5, 0.5 })
    check(building, "the factory building exists")
    player.selected = building
    check(player.selected and player.selected.name == "hyper-factory", "the player is hovering the building")
    remote.call(HF, "open_building", player.index)
    check(player.opened and player.opened.name == "hyper_factory_panel", "clicking the building opened the factory window")
  elseif e.tick == 7 then
    local p = panel(player)
    check(p, "the panel opened next to the input port")
    check(has_text(p, "Status:"), "status line")
    check(has_text(p, "Multiplier: x1"), "multiplier line")
    -- The Power tab holds the power form; tabs are buttons that rebuild the panel.
    local function tab(name)
      local found
      local function walk(el)
        if el.name == "hyper_factory_tab_" .. name then found = el end
        for _, c in pairs(el.children) do walk(c) end
      end
      walk(panel(player))
      return found
    end
    check(tab("overview") and tab("lines") and tab("power") and tab("products") and tab("ingredients") and tab("equipment"), "six tabs")
    check(has_text(p, "Products and byproducts") or has_text(p, "No entries"), "the All tab lists products")
    check(find(p, "hyper_factory_open_input") and find(p, "hyper_factory_open_output"), "inventory buttons")
    check(find(p, "hyper_factory_pause"), "a pause button")
    click(player, tab("power"))
    p = panel(player)
    check(has_text(p, "Power equipment"), "power section title")
    check(has_text(p, "None. The factory takes all its power from the grid."), "empty power list: " .. serpent.line(texts(p)))
    local form = find(p, "hf_gen_form")
    check(form and form["hf_gen_entity"] and form["hf_gen_count"] and form["hf_gen_fuel"], "the add form has its controls")
    check(find(p, "hyper_factory_gen_add"), "Add button")

    -- Add with nothing chosen: refused, nothing changes.
    click(player, find(p, "hyper_factory_gen_add"))
    check(#(info().plan.power or {}) == 0, "no equipment is added without a choice")

    -- Choose solar panels, count 4, press Add.
    p = panel(player)
    form = find(p, "hf_gen_form")
    form["hf_gen_entity"].elem_value = "solar-panel"
    form["hf_gen_count"].text = "4"
    click(player, find(p, "hyper_factory_gen_add"))
    local power = info().plan.power
    check(power and #power == 1 and power[1].name == "solar-panel" and power[1].count == 4, "four panels added: " .. serpent.line(power))
    check(player.get_item_count("solar-panel") == 0, "the player's panels moved into the factory")
    check(info().input.get_inventory(defines.inventory.chest).get_item_count("solar-panel") == 0, "and from the port into escrow")
    p = panel(player)
    check(p and has_text(p, "solar-panel"), "the panel was rebuilt and lists the panels: " .. serpent.line(p and texts(p)))
    check(not has_text(p, "None. The factory takes all its power from the grid."), "the empty note is gone")
    check(find(p, "hyper_factory_gen_remove"), "a remove button appeared")

    -- Remove it again with the x button.
    click(player, find(p, "hyper_factory_gen_remove"))
    check(#(info().plan.power or {}) == 0, "the panels were removed")
    p = panel(player)
    check(has_text(p, "None. The factory takes all its power from the grid."), "empty note is back")

    -- A boiler with coal chosen through the fuel button.
    form = find(p, "hf_gen_form")
    form["hf_gen_entity"].elem_value = "boiler"
    form["hf_gen_count"].text = "1"
    form["hf_gen_fuel"].elem_value = { type = "item", name = "coal" }
    click(player, find(p, "hyper_factory_gen_add"))
    power = info().plan.power
    check(power and #power == 1 and power[1].name == "boiler" and power[1].fuel == "coal", "boiler with coal added: " .. serpent.line(power))

    -- Something that cannot be added reports it instead of crashing: a steam engine with no steam source is fine, a
    -- non-equipment entity is rejected by the form filter, so test a bad count through the handler.
    p = panel(player)
    form = find(p, "hf_gen_form")
    form["hf_gen_entity"].elem_value = "steam-engine"
    form["hf_gen_count"].text = "0"
    click(player, find(p, "hyper_factory_gen_add"))
    check(#info().plan.power == 1, "a count of 0 is refused")

    -- The multiplier button lives on the Overview tab.
    click(player, tab("overview"))
    click(player, find(panel(player), "hyper_factory_mult_up"))
    check(info().target == 2, "multiplier raised to x2, got " .. tostring(info().target))
    check(has_text(panel(player), "Multiplier: x2"), "panel shows the new multiplier")
    say("panel checks done")

    -- Unpack closes the panel and removes the factory.
    click(player, find(panel(player), "hyper_factory_unpack"))
    check(remote.call(HF, "count") == 0, "unpack removed the factory")
    check(not panel(player), "the panel closed")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
