-- A factory of power equipment only: four fixed generators (KS-like wind turbines) and no machines are compressed.
-- Placed next to a pole with a consumer on the grid, it exports by default (nothing inside uses the power), says
-- "working", and the grid gets what the four native turbines make.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local N, WINDOW = 4, 600

local function info() return remote.call(HF, "info", storage.id) end
local function exported() return (info().totals.energy or {}).exported or 0 end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  local native
  for i = 0, N - 1 do
    native = assert(s.create_entity({ name = "hyper-test-wind", position = { -20.5 + i * 2, 0.5 }, force = "player" }))
  end
  storage.per_tick = native.power_production
  local tags, errs = remote.call(HF, "compress_area", 1, { { -22, -2 }, { -12, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(#tags.plan.steps == 0 and #tags.plan.power == 1, "a power-only plan: " .. serpent.line(tags.plan))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  local inv = info().input.get_inventory(defines.inventory.chest)
  for _, c in ipairs(tags.needs or {}) do inv.insert({ name = c.name, count = c.count }) end
  s.create_entity({ name = "substation", position = { 20, 6 }, force = "player" })
  storage.sink = s.create_entity({ name = "hyper-test-sink", position = { 23, 6 }, force = "player" })
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 300 then
    check(info().export, "a power-only factory exports by default")
    storage.mark = exported()
  elseif e.tick == 300 + WINDOW then
    local i = info()
    local got = exported() - storage.mark
    local want = N * storage.per_tick * WINDOW
    say(string.format("RESULT exported=%.0f J expected=%.0f status=%s", got, want, tostring(i.status)))
    check(i.status == "working", "status: " .. tostring(i.status))
    check(math.abs(got - want) <= 0.02 * want, "the grid gets the turbines' power")
    -- Switched off by the player, it stays off.
    remote.call(HF, "set_export", storage.id, false)
    check(not info().export, "export can be switched off")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
