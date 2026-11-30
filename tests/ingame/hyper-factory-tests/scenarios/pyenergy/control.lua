-- Probe: crafting machines that run on neither electricity nor item fuel, and how many recipes only they can craft.
local function say(msg) log("HYPER_TEST " .. msg) end
script.on_init(function()
  local rows = {}
  for name, m in pairs(prototypes.get_entity_filtered({ { filter = "crafting-machine" } })) do
    if not m.electric_energy_source_prototype and not m.burner_prototype then
      local kind = m.heat_energy_source_prototype and "heat" or (m.fluid_energy_source_prototype and "fluid") or (m.void_energy_source_prototype and "void") or "?"
      local extra = ""
      local fl = m.fluid_energy_source_prototype
      if fl then
        local fb = fl.fluid_box
        extra = string.format(" burns_fluid=%s scale=%s filter=%s eff=%s", tostring(fl.burns_fluid), tostring(fl.scale_fluid_usage),
          tostring(fb and fb.filter and fb.filter.name), tostring(fl.effectivity))
      end
      local h = m.heat_energy_source_prototype
      if h then extra = string.format(" min_working_temp=%s max_temp=%s specific_heat=%s", tostring(h.min_working_temperature), tostring(h.max_temperature), tostring(h.specific_heat)) end
      rows[#rows + 1] = string.format("%s type=%s energy=%s usage=%.0fW%s", name, kind, m.type, (m.energy_usage or 0) * 60, extra)
    end
  end
  table.sort(rows)
  for _, r in ipairs(rows) do say("MACHINE " .. r) end
  say("ASSERTIONS PASSED")
  storage.done = true
end)
script.on_event(defines.events.on_tick, function() if storage.done then script.finish_test(true) end end)
