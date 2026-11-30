-- Burner furnaces: two stone furnaces smelt a little ore and go idle, then get compressed. The factory must
-- recover the recipe from the idle furnace, burn the same fuel in fractional amounts per craft, and keep an
-- exact coal ledger (whole items taken from the port, the unburnt rest kept as credit).
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local COMPRESS, END = 600, 600 + 3600

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.furnaces = {}
  for i = 1, 2 do
    local f = assert(s.create_entity({ name = "stone-furnace", position = { -10 + i * 3, 0 }, force = "player" }))
    f.get_fuel_inventory().insert({ name = "coal", count = 5 })
    f.get_inventory(defines.inventory.crafter_input).insert({ name = "iron-ore", count = 2 })
    storage.furnaces[i] = f
  end
end)

script.on_event(defines.events.on_tick, function(e)
  local s = game.surfaces.nauvis
  if e.tick == COMPRESS then
    local f1 = storage.furnaces[1]
    check(f1.get_recipe() == nil, "furnace should be idle by now")
    check(f1.previous_recipe ~= nil, "idle furnace should remember its recipe")
    local tags, errs = remote.call(HF, "compress_area", 1, { { -9, -2 }, { -1, 2 } }, "player")
    check(tags, "compress failed: " .. serpent.line(errs))
    check(#tags.plan.steps == 1 and tags.plan.steps[1].fuel == "coal", "one coal-burning step: " .. serpent.line(tags.plan.steps))
    storage.id = remote.call(HF, "place", 1, { 10.5, 0.5 }, "player", tags)
    local info = remote.call(HF, "info", storage.id)
    local inv = info.input.get_inventory(defines.inventory.chest)
    -- Leftover coal and plates from the furnaces were moved into the ports on placement.
    storage.coal0 = inv.get_item_count("coal")
    storage.ore0 = inv.get_item_count("iron-ore")
    storage.fed_coal = inv.insert({ name = "coal", count = 20 })
    storage.fed_ore = inv.insert({ name = "iron-ore", count = 200 })
    storage.input = info.input
    say(string.format("compressed: start coal=%d ore=%d", storage.coal0, storage.ore0))
  elseif e.tick == END then
    local info = remote.call(HF, "info", storage.id)
    local c, p = info.totals.consumed, info.totals.produced
    local crafts = c["iron-ore/normal"] or 0
    check(crafts > 0, "no smelting, status " .. tostring(info.status))
    check((p["iron-plate/normal"] or 0) == crafts, "one plate per ore")
    -- stone furnace: 90 kW, speed 1, 3.2 s per plate, effectivity 1; coal 4 MJ; plus the 10 % surcharge
    local per = 90000 / 60 * 1.1 * (3.2 * 60) / 4e6
    local burned = c["coal/normal"] or 0
    check(math.abs(burned - crafts * per) < 1e-6, string.format("coal per craft %.6f vs %.6f", burned / crafts, per))
    local inv = storage.input.get_inventory(defines.inventory.chest)
    local taken = storage.coal0 + storage.fed_coal - inv.get_item_count("coal")
    check(taken >= burned - 1e-9 and taken - burned < 1, string.format("coal ledger: taken %d burned %.4f", taken, burned))
    check(storage.ore0 + storage.fed_ore - inv.get_item_count("iron-ore") == crafts, "ore ledger")
    say(string.format("RESULT plates=%d coal_burned=%.4f coal_taken=%d status=%s", crafts, burned, taken, tostring(info.status)))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
