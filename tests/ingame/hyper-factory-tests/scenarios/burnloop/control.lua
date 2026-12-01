-- A plan that feeds itself: a burner drill on coal, a burner drill on copper ore and a stone furnace on copper
-- plates, all three burning the coal the first drill mines. With an empty input it cannot start and must not say
-- "working"; a handful of coal starts it and from then on it runs on its own coal, plates reach the output port
-- every update and the surplus coal goes out too.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info() return remote.call(HF, "info", storage.id) end
local function out_count(name) return info().output.get_inventory(defines.inventory.chest).get_item_count(name) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 10 then
    local ok, err = remote.call(HF, "add_lines", storage.id, {
      { machine = "burner-mining-drill", resource = "coal", count = 1, fuel = "coal" },
      { machine = "burner-mining-drill", resource = "copper-ore", count = 1, fuel = "coal" },
      { machine = "stone-furnace", recipe = "copper-plate", count = 1, fuel = "coal" },
    })
    check(ok, "lines added: " .. tostring(err))
    local inv = info().input.get_inventory(defines.inventory.chest)
    inv.insert({ name = "burner-mining-drill", count = 2 })
    inv.insert({ name = "stone-furnace", count = 1 })
    say("steps " .. serpent.line(info().plan.steps))
  elseif e.tick == 400 then
    local i = info()
    say("empty input: status=" .. tostring(i.status) .. " produced=" .. serpent.line(i.totals.produced))
    check(i.multiplier == 1, "machines taken: " .. tostring(i.multiplier))
    check(i.status ~= "working", "nothing to burn is not 'working': " .. tostring(i.status))
    i.input.get_inventory(defines.inventory.chest).insert({ name = "coal", count = 5 })
    storage.fed = e.tick
  elseif storage.fed and e.tick == storage.fed + 3600 then
    local i = info()
    local p, c = i.totals.produced, i.totals.consumed
    say(string.format("RESULT after 60 s: status=%s coal mined=%s burned=%s plates=%s out plates=%d out coal=%d input coal=%d",
      tostring(i.status), tostring(p["coal/normal"]), tostring(c["coal/normal"]), tostring(p["copper-plate/normal"]),
      out_count("copper-plate"), out_count("coal"), i.input.get_inventory(defines.inventory.chest).get_item_count("coal")))
    check(i.status == "working", "running on its own coal: " .. tostring(i.status))
    -- Native rates: copper drill 0.25 ore/s, furnace 0.3125 plates/s (needs 0.3125 ore/s), so the furnace is fed
    -- by the drill: about 0.25 plates/s minus the start-up.
    check(out_count("copper-plate") > 10, "plates in the output port: " .. out_count("copper-plate"))
  elseif storage.fed and e.tick == storage.fed + 24000 then
    -- The coal drill makes more than the three machines burn: once the inner buffer (a stack) is full, the
    -- surplus goes to the output port and the drill keeps going.
    local i = info()
    local p, c = i.totals.produced, i.totals.consumed
    local mined = p["coal/normal"] or 0
    say(string.format("RESULT after 400 s: status=%s coal mined=%d burned=%.1f out coal=%d plates=%d", tostring(i.status),
      mined, c["coal/normal"] or 0, out_count("coal"), out_count("copper-plate")))
    check(i.status == "working", "still working: " .. tostring(i.status))
    check(out_count("coal") > 0, "surplus coal goes out")
    check(mined > 0.9 * 0.25 * 400, "the coal drill never stopped: " .. mined)
    -- The window: a burner-only plan has no power tab or card; rates switch between per tick, second and minute.
    local player = game.players[1]
    player.teleport({ 20.5, 4.5 })
    player.selected = player.surface.find_entity("hyper-factory", { 20.5, 0.5 })
    remote.call(HF, "open_building", player.index)
    local function find(el, name)
      if el.name:gsub("__%d+$", "") == name then return el end
      for _, ch in pairs(el.children) do local r = find(ch, name) if r then return r end end
    end
    local function has_text(el, needle)
      if type(el.caption) == "string" and el.caption:find(needle, 1, true) then return true end
      for _, ch in pairs(el.children) do if has_text(ch, needle) then return true end end
      return false
    end
    local w = player.gui.screen["hyper_factory_panel"]
    check(w and not find(w, "hyper_factory_tab_power") and not has_text(w, "Live power"), "no power tab or card for burners")
    check(has_text(w, "Per minute"), "rates per minute by default")
    remote.call(HF, "gui_click", find(w, "hyper_factory_rate_tick"), player.index)
    w = player.gui.screen["hyper_factory_panel"]
    check(has_text(w, "Per tick") and find(w, "hyper_factory_rate_tick").toggled, "rates per tick")
    remote.call(HF, "gui_click", find(w, "hyper_factory_rate_second"), player.index)
    check(has_text(player.gui.screen["hyper_factory_panel"], "Per second"), "rates per second")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
