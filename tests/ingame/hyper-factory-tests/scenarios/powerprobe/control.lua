-- Probe (not part of the suite): prints what the runtime API says about power prototypes, and compares a real
-- solar panel with the light formula at several times of day.
local function say(msg) log("HYPER_TEST " .. msg) end

local function try(f, ...)
  local ok, v = pcall(f, ...)
  if ok then return v end
  return "ERR " .. tostring(v):sub(1, 80)
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 2); s.force_generate_chunk_requests()
end)

local function attr(p, k) local ok, v = pcall(function() return p[k] end) return ok and tostring(v) or "-" end
local function meth(p, k, q) local ok, v = pcall(function() return p[k](q) end) return ok and tostring(v) or "-" end

local function dump(name)
  local p = prototypes.entity[name]
  if not p then say(name .. " missing") return end
  say(string.format("%s type=%s maxprod=%s maxenergy=%s maxusage=%s maxout=%s fluidusage=%s eff=%s maxT=%s targetT=%s mode=%s burns=%s day=%s night=%s prop=%s",
    name, p.type, meth(p, "get_max_energy_production", "normal"), meth(p, "get_max_energy", "normal"), meth(p, "get_max_energy_usage", "normal"),
    meth(p, "get_max_power_output", "normal"), meth(p, "get_fluid_usage_per_tick", "normal"), attr(p, "effectivity"), attr(p, "maximum_temperature"),
    attr(p, "target_temperature"), attr(p, "boiler_mode"), attr(p, "burns_fluid"), attr(p, "solar_panel_performance_at_day"),
    attr(p, "solar_panel_performance_at_night"), attr(p, "solar_panel_solar_coefficient_property")))
  say("  maxprod legendary=" .. meth(p, "get_max_energy_production", "legendary") .. " maxenergy legendary=" .. meth(p, "get_max_energy", "legendary"))
  local ok, fbs = pcall(function() return p.fluidbox_prototypes end)
  for i, fb in ipairs(ok and fbs or {}) do
    say(string.format("  fluidbox %d %s filter=%s", i, tostring(fb.production_type), fb.filter and fb.filter.name or "none"))
  end
  local es = p.electric_energy_source_prototype
  if es then say(string.format("  electric buffer=%s drain=%s", tostring(es.buffer_capacity), tostring(es.drain))) end
  local b = p.burner_prototype
  if b then say(string.format("  burner eff=%s", tostring(b.effectivity))) end
end

local function total() local a = storage.sink.energy if a > 4.9e6 then storage.sink.energy = 0 storage.base = (storage.base or 0) + a end return (storage.base or 0) + storage.sink.energy end

script.on_event(defines.events.on_tick, function(e)
  local s = game.surfaces.nauvis
  if e.tick == 1 then
    for _, n in ipairs({ "solar-panel", "boiler", "steam-engine", "steam-turbine", "accumulator", "heat-exchanger", "burner-generator" }) do dump(n) end
    say("solar-power property=" .. tostring(s.get_property("solar-power")) .. " mult=" .. tostring(s.solar_power_multiplier))
    s.freeze_daytime = true
    local panel = s.create_entity({ name = "solar-panel", position = { 0, 0 }, force = "player" })
    storage.pole = s.create_entity({ name = "big-electric-pole", position = { 2.5, 2.5 }, force = "player" })
    storage.sink = s.create_entity({ name = "accumulator", position = { 3, 0.5 }, force = "player" })
    storage.panel, storage.times, storage.i = panel, { 0, 0.2, 0.25, 0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7, 0.75, 0.8, 0.9 }, 1
    s.daytime = storage.times[1]
  end
  if not storage.times then return end
  -- every 60 ticks: sample start at +10, end at +40 (30 ticks), then next time of day
  local phase = (e.tick - 1) % 60
  if phase == 10 then storage.start = total()
  elseif phase == 40 and storage.i <= #storage.times then
    local per_tick = (total() - storage.start) / 30
    if storage.i == 1 then
      say("nets panel=" .. tostring(storage.panel.electric_network_id) .. " pole=" .. tostring(storage.pole.electric_network_id) .. " acc=" .. tostring(storage.sink.electric_network_id) .. " panel.energy=" .. tostring(storage.panel.energy) .. " acc.energy=" .. tostring(storage.sink.energy) .. " darkness=" .. s.darkness .. " daytime=" .. s.daytime .. " frozen=" .. tostring(s.freeze_daytime))
      say("input_counts " .. serpent.line(storage.pole.electric_network_statistics.input_counts) .. " sink energy " .. tostring(storage.sink.energy) .. " net=" .. tostring(storage.pole.electric_network_id))
    end
    say(string.format("daytime %.2f darkness %.4f solar J/tick %.2f (max 1000)", storage.times[storage.i], s.darkness, per_tick))
    storage.i = storage.i + 1
    if storage.i <= #storage.times then s.daytime = storage.times[storage.i] end
  end
  if storage.i > #storage.times then
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
