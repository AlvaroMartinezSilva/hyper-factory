-- Save and load: the fluid chain from the `fluids` test runs on an isolated headless server, which saves at
-- SAVE_TICK mid-production. A new process loads that save (test arg "verify") and runs on. Checks that the
-- factory, its ports, buffers, fluid stash and ledgers survive, and that it keeps producing after the load.
-- Run with: python tests/run_saveload.py
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg) check(math.abs(a - b) <= 1e-3 * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local SAVE_TICK = 900
local MORE = 900

local function setup()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  local force = game.forces.player
  for _, r in ipairs({ "sulfur", "sulfuric-acid" }) do force.recipes[r].enabled = true end
  for i, r in ipairs({ "sulfur", "sulfur", "sulfuric-acid" }) do
    local m = assert(s.create_entity({ name = "chemical-plant", position = { -20 + i * 4, 0 }, force = "player" }))
    m.set_recipe(r)
  end
  local tags, errs = remote.call(HF, "compress_area", 1, { { -20, -3 }, { -6, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  local pos = { 20.5, 0.5 }
  storage.id = remote.call(HF, "place", 1, pos, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  local function outside(port)
    local d = { x = port.position.x - pos[1], y = port.position.y - pos[2] }
    return { port.position.x + (d.x > 1 and 1 or d.x < -1 and -1 or 0), port.position.y + (d.y > 1 and 1 or d.y < -1 and -1 or 0) }
  end
  for k, port in pairs(info.fluid_in) do
    local pipe = assert(s.create_entity({ name = "infinity-pipe", position = outside(port), force = "player" }))
    pipe.set_infinity_pipe_filter({ name = k:match("^(.*)/"), percentage = 1, mode = "at-least" })
  end
  storage.out = info.fluid_out["sulfuric-acid/fluid"]
  assert(s.create_entity({ name = "pipe", position = outside(storage.out), force = "player" }))
  check(info.input.get_inventory(defines.inventory.chest).insert({ name = "iron-plate", count = 100 }) == 100, "plates")
  storage.fed_plates = 100
  say("setup done")
end

local function ledgers(info)
  local c, p = info.totals.consumed, info.totals.produced
  local acid_crafts = c["iron-plate/normal"] or 0
  local sulfur_made = p["sulfur/normal"] or 0
  near(c["water/fluid"] or 0, 30 * sulfur_made / 2 + 100 * acid_crafts, "water per craft")
  near(c["petroleum-gas/fluid"] or 0, 30 * sulfur_made / 2, "petroleum gas per craft")
  check((c["sulfur/normal"] or 0) == 5 * acid_crafts, "sulfur per acid craft")
  check(sulfur_made == (c["sulfur/normal"] or 0) + (info.pool["sulfur/normal"] or 0), "sulfur ledger")
  local made = p["sulfuric-acid/fluid"] or 0
  near(made, 50 * acid_crafts, "acid per craft")
  local seg = storage.out.has_fluid_segment(1) and storage.out.get_fluid_segment_fluid(1)
  near((seg and seg.amount or 0) + (info.pending["sulfuric-acid/fluid"] or 0), made, "acid ledger (pipes + waiting)")
  local plates_left = info.input.get_inventory(defines.inventory.chest).get_item_count("iron-plate")
  check(plates_left + acid_crafts == storage.fed_plates, "plate ledger")
  return acid_crafts, sulfur_made
end

script.on_event(defines.events.on_tick, function(e)
  if script.test_arg == "verify" then
    storage.loaded_at = storage.loaded_at or e.tick
    if e.tick == storage.loaded_at then
      local info = remote.call(HF, "info", storage.id)
      check(info, "factory missing after load")
      check(info.input.valid and storage.out.valid, "ports missing after load")
      local acid = ledgers(info)
      -- The factory may already have updated in this tick; the ledgers above must still balance exactly.
      check(acid >= storage.saved_acid, "crafts lost across the save: " .. acid .. " vs " .. storage.saved_acid)
      say(string.format("loaded at tick %d, acid crafts %d, fluid stash %s", e.tick, acid, serpent.line(info.fluid_stash)))
    elseif e.tick == storage.loaded_at + MORE then
      local info = remote.call(HF, "info", storage.id)
      local acid, sulfur = ledgers(info)
      check(acid > storage.saved_acid, "no production after load, status " .. tostring(info.status))
      say(string.format("RESULT before_save_acid=%d after_load_acid=%d sulfur=%d status=%s", storage.saved_acid, acid, sulfur, tostring(info.status)))
      say("ASSERTIONS PASSED")
      script.finish_test(true)
    end
  elseif not script.test_arg then
    if e.tick == 1 then setup()
    elseif e.tick == SAVE_TICK then
      local info = remote.call(HF, "info", storage.id)
      storage.saved_acid = ledgers(info)
      check(storage.saved_acid > 0, "nothing made before the save, status " .. tostring(info.status))
      say("saving with acid crafts " .. storage.saved_acid)
      game.server_save("hyper-persist")
    end
  end
end)
