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
    check(out_count("coal") > 0, "surplus coal goes out")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
