-- Partial operation: a building whose plan has 4 burner drills but only holds 2 runs at about half speed instead of
-- waiting for all of them; with all 4 it runs at full speed. With no drill at all it waits.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info() return remote.call(HF, "info", storage.id) end
local function coal() return info().totals.produced["coal/normal"] or 0 end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 3 then
    local ok, err = remote.call(HF, "add_lines", storage.id, { { machine = "burner-mining-drill", resource = "coal", count = 4 } }, nil)
    check(ok, "add_lines: " .. tostring(err))
    check(info().multiplier == 0, "no drill: waits, multiplier " .. tostring(info().multiplier))
    info().input.get_inventory(defines.inventory.chest).insert({ name = "burner-mining-drill", count = 2 })
    info().input.get_inventory(defines.inventory.chest).insert({ name = "coal", count = 200 })
    storage.t0 = e.tick
  elseif e.tick == 1500 then
    local i = info()
    say("status: " .. tostring(i.status))
    check(i.multiplier == 1, "2 of 4 drills run: multiplier " .. tostring(i.multiplier))
    storage.half = coal()
    say("coal after 1500 ticks with 2 of 4 drills: " .. storage.half)
    check(storage.half > 0, "it produced coal with half the drills")
    info().input.get_inventory(defines.inventory.chest).insert({ name = "burner-mining-drill", count = 2 })
    storage.full0 = storage.half
  elseif e.tick == 3000 then
    local i = info()
    check(not tostring(i.status):find("needs", 1, true), "all 4 drills: nothing missing: " .. tostring(i.status))
    local second = coal() - storage.full0
    say("coal in the next 1500 ticks with 4 drills: " .. second .. " (first 1500: " .. storage.half .. ")")
    check(second > storage.half * 1.4, "full speed makes clearly more coal than half speed")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
