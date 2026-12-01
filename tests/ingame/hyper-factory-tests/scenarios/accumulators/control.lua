-- A factory that is only accumulators: it stores grid energy while the grid has surplus (a source with nobody to feed),
-- and hands it back when the grid asks (a sink with no source).
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info() return remote.call(HF, "info", storage.id) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  for i = 0, 1 do assert(s.create_entity({ name = "accumulator", position = { -20 + i * 2, 0 }, force = "player" })) end
  local tags, errs = remote.call(HF, "compress_area", 1, { { -22, -2 }, { -16, 2 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(#tags.plan.steps == 0 and #tags.plan.power == 1, "an accumulators-only plan: " .. serpent.line(tags.plan))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  local inv = info().input.get_inventory(defines.inventory.chest)
  for _, c in ipairs(tags.needs or {}) do inv.insert({ name = c.name, count = c.count }) end
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e10
end)

script.on_event(defines.events.on_tick, function(e)
  local s = game.surfaces.nauvis
  if e.tick == 900 then
    local i = info()
    check(i.compiled and i.compiled.power and i.compiled.power.reserve_cap > 0, "accumulators compiled as a reserve")
    storage.stored = i.reserve or 0
    say("status " .. tostring(i.status) .. " last " .. serpent.line(i.last) .. " buf " .. tostring(i.input and i.input.valid))
    say("stored after 900 ticks: " .. storage.stored .. " J of " .. i.compiled.power.reserve_cap)
    check(storage.stored > 1e6, "it stored energy from the grid: " .. storage.stored)
    -- Swap the source for a sink: the grid now asks, the accumulators answer.
    storage.src.destroy()
    s.create_entity({ name = "hyper-test-sink", position = { 29, 6 }, force = "player" })
  elseif e.tick == 1500 then
    local i = info()
    local exported = (i.totals.energy or {}).exported or 0
    say("reserve " .. (i.reserve or 0) .. " exported " .. exported)
    check((i.reserve or 0) < storage.stored, "the reserve went down serving the grid")
    check(exported > 1e5, "energy was exported to the grid: " .. exported)
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
