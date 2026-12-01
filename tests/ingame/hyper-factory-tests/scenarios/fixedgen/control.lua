-- Fixed generators (KS Power's wind turbine: an electric energy interface making 15 kW with no script). Ten of them
-- and a gear assembler are compressed at night; the factory must credit exactly what the native turbines make
-- (their own power_production), day or night. A turbine whose output a script changed is refused, and so are
-- interfaces that are not plain generators (the test source and sink), by the library form's check too.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg) check(math.abs(a - b) <= 1e-6 * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end

local N = 10
local WINDOW = 600

local function free() return (remote.call(HF, "info", storage.id).totals.energy or {}).free or 0 end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  s.freeze_daytime = true
  s.daytime = 0.5   -- midnight: solar would make nothing, a fixed generator does not care
  local native
  for i = 0, N - 1 do
    native = assert(s.create_entity({ name = "hyper-test-wind", position = { -20.5 + (i % 5) * 2, -6.5 + math.floor(i / 5) * 2 }, force = "player" }))
  end
  storage.per_tick = native.power_production
  check(storage.per_tick > 0, "the native turbine makes power: " .. storage.per_tick)
  local m = assert(s.create_entity({ name = "assembling-machine-1", position = { -11.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  -- The test source and sink are interfaces too, inside the area: they are not generators and must be left out.
  s.create_entity({ name = "hyper-test-source", position = { -14.5, -1.5 }, force = "player" })
  s.create_entity({ name = "hyper-test-sink", position = { -16.5, -1.5 }, force = "player" })
  local tags, errs = remote.call(HF, "compress_area", 1, { { -22, -8 }, { -8, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(tags.plan.power and #tags.plan.power == 1 and tags.plan.power[1].name == "hyper-test-wind" and tags.plan.power[1].count == N,
    "ten turbines recorded, nothing else: " .. serpent.line(tags.plan.power))
  local got = {}
  for _, c in ipairs(tags.needs or tags.plan.escrow or {}) do got[c.name] = (got[c.name] or 0) + c.count end
  check(got["hyper-test-wind"] == N, "the turbines are returned as items: " .. serpent.line(got))

  -- A turbine a script turned up: refused with a reason, not approximated.
  local odd = assert(s.create_entity({ name = "hyper-test-wind", position = { -40.5, 0.5 }, force = "player" }))
  odd.power_production = storage.per_tick * 2
  local t2, e2 = remote.call(HF, "compile_area", 1, { { -42, -2 }, { -39, 2 } }, "player")
  check(not t2 and e2 and serpent.line(e2):find("set by a script", 1, true), "a scripted turbine is refused: " .. serpent.line(e2))
  say("scripted turbine refused: " .. serpent.line(e2))

  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  local info = remote.call(HF, "info", storage.id)
  check(info.input.get_inventory(defines.inventory.chest).insert({ name = "iron-plate", count = 2000 }) == 2000, "plates")
  for _, c in ipairs(tags.needs or {}) do info.input.get_inventory(defines.inventory.chest).insert({ name = c.name, count = c.count }) end
  -- No pole and no grid: the turbines are the factory's only power.
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 120 then
    storage.mark = free()
  elseif e.tick == 120 + WINDOW then
    local got = free() - storage.mark
    near(got, N * storage.per_tick * WINDOW, "free energy credited equals ten native turbines")
    local info = remote.call(HF, "info", storage.id)
    local gears = info.totals.produced["iron-gear-wheel/normal"] or 0
    check(gears > 0, "the factory runs on the turbines alone")
    say(string.format("RESULT per_turbine=%.3f J/tick free=%.0f expected=%.0f gears=%d status=%s", storage.per_tick, got,
      N * storage.per_tick * WINDOW, gears, tostring(info.status)))
    -- Manual add in the library uses the same check.
    local lib_ok = remote.call(HF, "check_power", { name = "hyper-test-wind", count = 2 })
    local sink_ok, sink_err = remote.call(HF, "check_power", { name = "hyper-test-sink", count = 1 })
    local src_ok, src_err = remote.call(HF, "check_power", { name = "hyper-test-source", count = 1 })
    check(lib_ok and not sink_ok and not src_ok, "form check: wind yes, sink and source no: " .. tostring(sink_err) .. " / " .. tostring(src_err))
    say("form check: sink: " .. tostring(sink_err) .. "; source: " .. tostring(src_err))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
