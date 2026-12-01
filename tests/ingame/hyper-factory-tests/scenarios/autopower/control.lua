-- Renewable equipment needs no registering: solar panels put in the input port join the plan by themselves, scaled by the
-- multiplier; an item that is not renewable (a boiler) is left in the port.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info(id) return remote.call(HF, "info", id) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
  local ok, err = remote.call(HF, "add_lines", storage.id, { { machine = "assembling-machine-1", recipe = "iron-gear-wheel", count = 1 } })
  check(ok, "line added: " .. tostring(err))
  local inv = info(storage.id).input.get_inventory(defines.inventory.chest)
  inv.insert({ name = "assembling-machine-1", count = 1 })
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 30 then
    local inv = info(storage.id).input.get_inventory(defines.inventory.chest)
    check((info(storage.id).plan.power or {})[1] == nil, "no power equipment yet")
    check(inv.insert({ name = "solar-panel", count = 4 }) == 4, "panels in the port")
    check(inv.insert({ name = "boiler", count = 1 }) == 1, "a boiler in the port")
  elseif e.tick == 400 then
    local i = info(storage.id)
    local power = i.plan.power
    check(power and #power >= 1, "the panels were registered: " .. serpent.line(power))
    local panels = 0
    for _, p in ipairs(power) do
      check(p.name ~= "boiler", "a boiler is not registered by itself")
      if p.name == "solar-panel" then panels = panels + p.count end
    end
    check(panels == 4, "four panels registered, got " .. panels)
    local inv = i.input.get_inventory(defines.inventory.chest)
    check(inv.get_item_count("solar-panel") == 0, "the panels left the input port")
    check(inv.get_item_count("boiler") == 1, "the boiler stayed in the port")
    check(i.compiled and i.compiled.power and #i.compiled.power.free > 0, "the factory compiled with free sources")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
