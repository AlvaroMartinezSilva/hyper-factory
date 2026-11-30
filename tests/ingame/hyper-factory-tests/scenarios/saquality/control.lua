-- Quality (Space Age): one machine with quality modules makes gears from normal plates, a second one runs the
-- uncommon gear recipe on uncommon plates. Only uncommon and rare are unlocked, so nothing may come out epic.
-- Checks: uncommon plates are the second step's ingredient, the quality spread of the first step's gears
-- matches effect * next_probability and the chain probabilities, and gear ledgers are exact.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local END = 3600

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered({ area = { { -40, -40 }, { 40, 40 } } })) do if e.type ~= "character" then e.destroy() end end
  local force = game.forces.player
  force.recipes["iron-gear-wheel"].enabled = true
  for _, q in ipairs({ "uncommon", "rare" }) do force.unlock_quality(q) end
  for _, q in ipairs({ "epic", "legendary" }) do force.lock_quality(q) end

  local a = assert(s.create_entity({ name = "assembling-machine-3", position = { -10, 0 }, force = "player" }))
  a.set_recipe("iron-gear-wheel")
  local mods = a.get_inventory(defines.inventory.crafter_modules)
  check(mods.insert({ name = "quality-module-3", count = 4 }) == 4, "quality modules")
  storage.effect = a.effects.quality
  check(storage.effect and storage.effect > 0, "machine has a quality effect: " .. serpent.line(a.effects))
  local b = assert(s.create_entity({ name = "assembling-machine-3", position = { -5, 0 }, force = "player" }))
  b.set_recipe("iron-gear-wheel", "uncommon")
  local _, bq = b.get_recipe()
  check(bq and bq.name == "uncommon", "uncommon recipe set")

  local tags, errs = remote.call(HF, "compress_area", 1, { { -13, -3 }, { -2, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  local src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  src.energy = 1e9
  -- Native reference: 20 identical machines fed and emptied by script, to measure the real upgrade rate.
  storage.native, storage.native_out = {}, {}
  for i = 0, 19 do
    local m = assert(s.create_entity({ name = "assembling-machine-3", position = { -30 + (i % 5) * 4, 12 + math.floor(i / 5) * 4 }, force = "player" }))
    m.set_recipe("iron-gear-wheel")
    m.get_inventory(defines.inventory.crafter_modules).insert({ name = "quality-module-3", count = 4 })
    storage.native[#storage.native + 1] = m
  end
  for x = -30, -14, 8 do for y = 10, 26, 8 do s.create_entity({ name = "substation", position = { x, y }, force = "player" }) end end
  local nsrc = s.create_entity({ name = "hyper-test-source", position = { -34, 18 }, force = "player" })
  nsrc.energy = 1e9
  storage.nsrc = nsrc
  s.create_entity({ name = "substation", position = { -36, 18 }, force = "player" })

  local info = remote.call(HF, "info", storage.id)
  local inv = info.input.get_inventory(defines.inventory.chest)
  check(inv.insert({ name = "iron-plate", count = 2000 }) == 2000, "normal plates")
  check(inv.insert({ name = "iron-plate", quality = "uncommon", count = 400 }) == 400, "uncommon plates")
  say(string.format("setup done, quality effect %.3f", storage.effect))
end)

local NATIVE_END = 36000

local function feed_native()
  storage.nsrc.energy = 1e9
  for _, m in ipairs(storage.native) do
    local inp = m.get_inventory(defines.inventory.crafter_input)
    if inp.get_item_count("iron-plate") < 10 then inp.insert({ name = "iron-plate", count = 20 }) end
    local out = m.get_inventory(defines.inventory.crafter_output)
    for _, c in pairs(out.get_contents()) do
      storage.native_out[c.quality] = (storage.native_out[c.quality] or 0) + c.count
    end
    out.clear()
  end
end

script.on_event(defines.events.on_tick, function(e)
  if storage.native then
    feed_native()
    if e.tick == NATIVE_END then
      local n = storage.native_out
      local total = 0
      for _, v in pairs(n) do total = total + v end
      local upgraded = total - (n.normal or 0)
      local up = math.min(1, storage.effect * prototypes.quality.normal.next_probability)
      local sigma = math.sqrt(total * up * (1 - up))
      say(string.format("NATIVE gears=%d upgraded=%d (%.4f) expected %.4f, %.1f sigma, by quality %s",
        total, upgraded, upgraded / total, up, math.abs(upgraded - total * up) / sigma, serpent.line(n)))
      check(math.abs(upgraded - total * up) < 4 * sigma, "native upgrade rate differs from effect * next_probability")
      -- Chain: of the upgraded gears, the share that went one level further.
      local unc = prototypes.quality.uncommon
      local chain = unc.chain_probability or unc.next_probability
      local rare = n.rare or 0
      local csigma = math.sqrt(upgraded * chain * (1 - chain))
      local qp = {}
      for name, q in pairs(prototypes.quality) do qp[name] = { next = q.next_probability, chain = q.chain_probability, level = q.level } end
      say(string.format("NATIVE chain rare=%d of %d (%.4f) expected %.4f, %.1f sigma; qualities %s",
        rare, upgraded, rare / upgraded, chain, math.abs(rare - upgraded * chain) / csigma, serpent.line(qp)))
      check(math.abs(rare - upgraded * chain) < 4 * csigma, "native chain rate differs from chain_probability")
      say("ASSERTIONS PASSED")
      script.finish_test(true)
    end
  end
  if e.tick ~= END then return end
  local info = remote.call(HF, "info", storage.id)
  local c, p = info.totals.consumed, info.totals.produced
  local crafts1 = (c["iron-plate/normal"] or 0) / 2
  local crafts2 = (c["iron-plate/uncommon"] or 0) / 2
  check(crafts1 > 0 and crafts2 > 0, "both steps run, status " .. tostring(info.status) .. " " .. serpent.line(c))
  check(crafts1 == math.floor(crafts1) and crafts2 == math.floor(crafts2), "whole crafts")
  -- Expected spread, computed here from the prototypes independently of the mod.
  local normal = prototypes.quality.normal
  local up = math.min(1, storage.effect * normal.next_probability)
  local unc = prototypes.quality.uncommon
  local chain = unc.chain_probability or unc.next_probability
  local exp = { normal = crafts1 * (1 - up), uncommon = crafts1 * up * (1 - chain), rare = crafts1 * up * chain }
  local got = { normal = p["iron-gear-wheel/normal"] or 0, uncommon = (p["iron-gear-wheel/uncommon"] or 0) - crafts2, rare = p["iron-gear-wheel/rare"] or 0 }
  for _, q in ipairs({ "normal", "uncommon", "rare" }) do
    check(math.abs(got[q] - exp[q]) < 1 + 1e-9, string.format("%s gears %d vs expected %.3f", q, got[q], exp[q]))
  end
  check(not p["iron-gear-wheel/epic"] and not p["iron-gear-wheel/legendary"], "no gears above the unlocked qualities")
  check(got.normal + got.uncommon + got.rare <= crafts1 and got.normal + got.uncommon + got.rare > crafts1 - 3, "gear total per craft")
  -- Output ledger: every gear made is in the output port or waiting.
  local out = info.output.get_inventory(defines.inventory.chest)
  for _, q in ipairs({ "normal", "uncommon", "rare" }) do
    local k = "iron-gear-wheel/" .. q
    check(out.get_item_count({ name = "iron-gear-wheel", quality = q }) + (info.pending[k] or 0) == (p[k] or 0), "ledger " .. k)
  end
  say(string.format("RESULT crafts=%d+%d gears normal=%d uncommon=%d rare=%d expected=%.2f/%.2f/%.2f status=%s",
    crafts1, crafts2, got.normal, got.uncommon, got.rare, exp.normal, exp.uncommon, exp.rare, tostring(info.status)))
end)
