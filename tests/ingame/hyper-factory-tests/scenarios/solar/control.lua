-- Solar power inside a factory: 4 panels (1000 J per tick each at full light), 2 accumulators and one gear
-- assembler. The day is frozen at different times; the energy the factory credits from its panels must follow the
-- measured light curve (1 / 0.5 / 0) and the surface's solar-power property, accumulators must charge by day and pay
-- at night, and the energy ledger must close exactly.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg, rel) check(math.abs(a - b) <= (rel or 1e-6) * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end

local WINDOW = 600   -- ten factory updates
-- phases: { set at tick, daytime, solar-power property, expected light factor }
local PHASES = {
  { at = 61,   daytime = 0,    prop = 100, factor = 1,   name = "full light" },
  { at = 721,  daytime = 0.35, prop = 100, factor = 0.5, name = "half light" },
  { at = 1381, daytime = 0.5,  prop = 100, factor = 0,   name = "night" },
  { at = 2041, daytime = 0,    prop = 50,  factor = 0.5, name = "half solar-power property" },
}
local FREE_PER_TICK = 4 * 1000

-- A copy of the running ledger (it is zero until the first update creates it).
local function energy()
  local en = remote.call(HF, "info", storage.id).totals.energy or {}
  return { used = en.used or 0, grid = en.grid or 0, free = en.free or 0, generated = en.generated or 0, lost = en.lost or 0 }
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  s.freeze_daytime = true
  s.daytime = 0
  for i = 0, 3 do assert(s.create_entity({ name = "solar-panel", position = { -18.5 + i * 3, -5.5 }, force = "player" })) end
  for i = 0, 1 do assert(s.create_entity({ name = "accumulator", position = { -18 + i * 3, -1 }, force = "player" })) end
  local m = assert(s.create_entity({ name = "assembling-machine-1", position = { -11.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  local tags, errs = remote.call(HF, "compress_area", 1, { { -21, -8 }, { -8, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(tags.plan.power and #tags.plan.power == 2, "panels and accumulators recorded: " .. serpent.line(tags.plan.power))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  storage.input = info.input
  check(info.input.get_inventory(defines.inventory.chest).insert({ name = "iron-plate", count = 1000 }) == 1000, "plates")
  storage.marks = {}
  say("setup done, light property " .. tostring(s.get_property("solar-power")))
end)

script.on_event(defines.events.on_tick, function(e)
  local s = game.surfaces.nauvis
  for i, ph in ipairs(PHASES) do
    if e.tick == ph.at then
      s.daytime = ph.daytime
      s.set_property("solar-power", ph.prop)
      storage.marks[i] = { start = energy(), reserve = remote.call(HF, "info", storage.id).reserve }
    elseif e.tick == ph.at + WINDOW then
      local now, was = energy(), storage.marks[i].start
      local info = remote.call(HF, "info", storage.id)
      local free = now.free - was.free
      near(free, FREE_PER_TICK * WINDOW * ph.factor, ph.name .. ": solar energy credited", 1e-6)
      say(string.format("%s: free=%.0f expected=%.0f grid=%.0f reserve %.0f -> %.0f", ph.name, free, FREE_PER_TICK * WINDOW * ph.factor,
        now.grid - was.grid, storage.marks[i].reserve or 0, info.reserve or 0))
      if ph.name == "full light" then
        check((info.reserve or 0) > storage.marks[i].reserve, "accumulators charge when the panels give more than the load")
        check(now.grid - was.grid < 1e-6, "the grid pays nothing by day")
      elseif ph.name == "night" then
        -- No sun: accumulators carry the assembler (82500 J per update) until empty, then the grid.
        check((info.reserve or 0) < storage.marks[i].reserve, "accumulators discharge at night")
        local used = now.used - was.used
        near((now.grid - was.grid) + (now.generated - was.generated) + free + (storage.marks[i].reserve or 0), used + (info.reserve or 0) + (now.lost - was.lost), "night energy ledger")
      end
    end
  end
  if e.tick == PHASES[#PHASES].at + WINDOW then
    local info = remote.call(HF, "info", storage.id)
    local en = info.totals.energy
    near(en.grid + en.free + en.generated, en.used + (info.reserve or 0) + en.lost, "whole-run energy ledger", 1e-6)
    say(string.format("RESULT used=%.0f free=%.0f grid=%.0f lost=%.0f reserve=%.0f status=%s", en.used, en.free, en.grid, en.lost, info.reserve or 0, tostring(info.status)))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
