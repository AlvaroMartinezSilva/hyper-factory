-- Byproduct buffers and the final product, and feeding a building from the player's inventory.
-- Two factories of ten burner drills on iron ore. A limits iron ore to 30 (the output inventory included): its ore must stop
-- near 30. B has the same limit but iron ore marked as the final product, so it is never limited and keeps growing.
-- C is fed with the "Insert from inventory" action: a player carrying drills and coal gets both moved in.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info(id) return remote.call(HF, "info", id) end
local END = 3300

local function setup(s, pos)
  local id = remote.call(HF, "place", 1, pos, "player", nil)
  local ok, err = remote.call(HF, "add_lines", id, { { machine = "burner-mining-drill", resource = "iron-ore", count = 10 } })
  check(ok, "lines added: " .. tostring(err))
  local inv = info(id).input.get_inventory(defines.inventory.chest)
  inv.insert({ name = "burner-mining-drill", count = 10 })
  inv.insert({ name = "coal", count = 150 })
  return id
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.a = setup(s, { 20.5, 0.5 })
  storage.b = setup(s, { 40.5, 0.5 })
  remote.call(HF, "set_buffer", storage.a, "iron-ore/normal", 30)
  remote.call(HF, "set_buffer", storage.b, "iron-ore/normal", 30)
  remote.call(HF, "set_final", storage.b, "iron-ore/normal")
  -- D mines coal with burner drills that burn coal: coal is both fuel and product, and its surplus is limited to 30.
  storage.d = remote.call(HF, "place", 1, { 80.5, 0.5 }, "player", nil)
  check(remote.call(HF, "add_lines", storage.d, { { machine = "burner-mining-drill", resource = "coal", count = 10 } }), "D lines")
  local dinv = info(storage.d).input.get_inventory(defines.inventory.chest)
  dinv.insert({ name = "burner-mining-drill", count = 10 })
  dinv.insert({ name = "coal", count = 50 })
  remote.call(HF, "set_buffer", storage.d, "coal/normal", 30)
  storage.c = remote.call(HF, "place", 1, { 60.5, 0.5 }, "player", nil)
  check(remote.call(HF, "add_lines", storage.c, { { machine = "burner-mining-drill", resource = "coal", count = 2 } }), "C lines")
end)

local function held(id)
  return info(id).output.get_inventory(defines.inventory.chest).get_item_count("iron-ore")
end

script.on_event(defines.events.on_tick, function(e)
  local player = game.players[1]
  if e.tick == 5 then
    player.teleport({ 60.5, 4.5 })
    check(player.insert({ name = "burner-mining-drill", count = 2 }) == 2, "player carries 2 drills")
    check(player.insert({ name = "coal", count = 20 }) == 20, "player carries 20 coal")
    local moved = remote.call(HF, "take_items", storage.c, player.index)
    check(moved >= 22, "drills and coal moved in, moved " .. tostring(moved))
    check(player.get_item_count("coal") == 0, "the player's coal went into the building")
    local inv = info(storage.c).input.get_inventory(defines.inventory.chest)
    check(inv.get_item_count("coal") >= 20, "the coal is in the input port: " .. inv.get_item_count("coal"))
  elseif e.tick == END then
    local a, b = held(storage.a), held(storage.b)
    say("RESULT limited=" .. a .. " final=" .. b .. " status " .. tostring(info(storage.a).status))
    check(a > 0, "A produced some coal")
    check(a <= 36, "A's coal stays near its limit of 30, got " .. a)
    check(b > a + 20, "B's final product is not limited: " .. b .. " vs " .. a)
    local coal = info(storage.d).output.get_inventory(defines.inventory.chest).get_item_count("coal")
    say("coal limited at " .. coal .. " status " .. tostring(info(storage.d).status))
    check(coal > 0 and coal <= 38, "an item the factory also burns can be limited too, got " .. coal)
    check(info(storage.c).multiplier == 1, "C runs on what the player inserted: " .. tostring(info(storage.c).multiplier))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
