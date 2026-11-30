-- Space Age spoilage: a biochamber (burner, burns spoilable nutrients) making nutrients from spoilable yumako
-- mash. Checks that spoilable recipes compress, that half-spoiled items moved out of the machine keep their
-- freshness (never rejuvenated), and that the factory burns nutrients and produces nutrients.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  local force = game.forces.player
  force.recipes["nutrients-from-yumako-mash"].enabled = true
  local m = assert(s.create_entity({ name = "biochamber", position = { 0.5, 0.5 }, force = "player" }))
  assert(m.set_recipe("nutrients-from-yumako-mash"))
  m.burner.inventory.insert({ name = "nutrients", count = 5 })
  local input = m.get_inventory(defines.inventory.crafter_input)
  check(input.insert({ name = "yumako-mash", count = 10, spoil_percent = 0.4 }) == 10, "mash into machine")
  local tags, errs = remote.call(HF, "compress_area", 1, { { -2, -2 }, { 3, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(tags.plan.steps[1].fuel == "nutrients", "burns nutrients: " .. serpent.line(tags.plan.steps[1]))
  storage.id = remote.call(HF, "place", 1, { 10.5, 0.5 }, "player", tags)
  local info = remote.call(HF, "info", storage.id)
  local inv = info.input.get_inventory(defines.inventory.chest)
  local oldest = 0
  for i = 1, #inv do
    local st = inv[i]
    if st.valid_for_read and st.name == "yumako-mash" then oldest = math.max(oldest, st.spoil_percent) end
  end
  check(oldest >= 0.4 - 1e-6, "moved mash must keep its age, got spoil " .. oldest)
  say(string.format("moved mash keeps spoil %.3f", oldest))
  inv.insert({ name = "yumako-mash", count = 100 })
  inv.insert({ name = "nutrients", count = 20 })
  storage.input = info.input
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick ~= 1800 then return end
  local info = remote.call(HF, "info", storage.id)
  local c, p = info.totals.consumed, info.totals.produced
  local crafts = c["yumako-mash/normal"] or 0
  check(crafts > 0, "no crafts, status " .. tostring(info.status))
  check((c["nutrients/normal"] or 0) > 0, "burned some nutrients as fuel")
  check((p["nutrients/normal"] or 0) > 0, "made nutrients")
  say(string.format("RESULT mash_used=%d nutrients_made=%d nutrients_burned=%.3f status=%s",
    c["yumako-mash/normal"] or 0, p["nutrients/normal"] or 0, c["nutrients/normal"] or 0, tostring(info.status)))
  say("ASSERTIONS PASSED")
  script.finish_test(true)
end)
