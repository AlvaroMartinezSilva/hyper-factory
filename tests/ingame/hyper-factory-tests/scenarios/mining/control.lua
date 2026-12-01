-- Mining drills and hand-made lines. (A) An empty frame is configured with three burner mining drills on coal and nothing
-- else: they must run on coal from the input port alone, with an exact fuel ledger. (B) A real burner drill on a coal
-- patch is compressed and placed. (C) Pause stops production, the management center lists both factories and
-- resumes them, and a hand-made line can be removed again.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info(id) return remote.call(HF, "info", id) end
local START, MID, END = 10, 1810, 3700

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.a = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
  -- B: a coal patch with a burner drill on it, fuelled once.
  for x = -22, -19 do
    for y = -1, 2 do s.create_entity({ name = "coal", position = { x + 0.5, y + 0.5 }, amount = 100000 }) end
  end
  local d = assert(s.create_entity({ name = "burner-mining-drill", position = { -20, 0.5 }, direction = defines.direction.north, force = "player" }))
  d.burner.inventory.insert({ name = "coal", count = 5 })
  storage.drill = d
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick == START then
    local a = info(storage.a)
    check(a and a.status == "unconfigured", "an empty frame is unconfigured: " .. tostring(a and a.status))
    -- Refused cleanly: no machine, an infinite resource, a drill that cannot mine it.
    local ok, err = remote.call(HF, "add_lines", storage.a, { { count = 1, resource = "coal" } })
    check(not ok and err, "no machine is refused: " .. tostring(err))
    ok, err = remote.call(HF, "add_lines", storage.a, { { machine = "burner-mining-drill", resource = "crude-oil", count = 1 } })
    check(not ok, "an infinite resource is refused: " .. tostring(err))
    ok, err = remote.call(HF, "add_lines", storage.a, { { machine = "burner-mining-drill", resource = "uranium-ore", count = 1 } })
    check(not ok, "a drill that cannot mine it is refused: " .. tostring(err))
    check(info(storage.a).plan == nil, "refused lines leave the frame empty")
    -- A: three burner drills on coal, no fuel chosen (defaults to coal).
    ok, err = remote.call(HF, "add_lines", storage.a, { { machine = "burner-mining-drill", resource = "coal", count = 3 } })
    check(ok, "burner drills on coal were added: " .. tostring(err))
    a = info(storage.a)
    check(#a.plan.steps == 1 and a.plan.steps[1].mining == "coal" and a.plan.steps[1].fuel == "coal", "one coal step burning coal: " .. serpent.line(a.plan.steps))
    check(a.multiplier == 0 and a.needs, "waits for its drills: " .. tostring(a.multiplier))
    local inv = a.input.get_inventory(defines.inventory.chest)
    check(inv.insert({ name = "burner-mining-drill", count = 3 }) == 3, "drills delivered to the input port")
    storage.fed = inv.insert({ name = "coal", count = 40 })
    storage.input = a.input
    storage.start = e.tick
    -- B: compress the real drill.
    local tags, errs = remote.call(HF, "compress_area", 1, { { -24, -3 }, { -17, 4 } }, "player")
    check(tags, "compressing a drill on coal: " .. serpent.line(errs))
    check(#tags.plan.steps == 1 and tags.plan.steps[1].mining == "coal" and tags.plan.steps[1].fuel == "coal", "drill step: " .. serpent.line(tags.plan.steps))
    check(not storage.drill.valid, "the drill was removed")
    storage.b = remote.call(HF, "place", 1, { 40.5, 0.5 }, "player", tags)
    local b = info(storage.b)
    check(b.multiplier == 1, "the compressed drill runs at x1")
    b.input.get_inventory(defines.inventory.chest).insert({ name = "coal", count = 20 })
  elseif e.tick == MID then
    local a = info(storage.a)
    check(a.multiplier == 1, "three drills in escrow, running x1: " .. tostring(a.multiplier) .. " " .. tostring(a.status))
    check((a.totals.produced["coal/normal"] or 0) > 0, "A mined coal, status " .. tostring(a.status))
    -- Pause A and see production stop.
    remote.call(HF, "set_paused", storage.a, true)
    storage.paused_at = info(storage.a).totals.produced["coal/normal"]
  elseif e.tick == MID + 600 then
    local a = info(storage.a)
    check(a.status == "paused", "status paused: " .. tostring(a.status))
    check(a.totals.produced["coal/normal"] == storage.paused_at, "nothing is produced while paused")
    remote.call(HF, "set_paused", storage.a, false)
    -- The management center lists both factories.
    local player = game.players[1]
    remote.call(HF, "open_management", player.index)
    local mg = player.gui.screen["hyper_factory_management"]
    check(mg, "the management center opened")
    local function find(el, name)
      if el.name:gsub("__%d+$", "") == name then return el end
      for _, c in pairs(el.children) do local r = find(c, name) if r then return r end end
    end
    local toggle = find(mg, "hyper_factory_mg_toggle")
    check(toggle, "a pause button per factory")
    remote.call(HF, "gui_click", toggle, player.index)
    check(remote.call(HF, "info", storage.a).status ~= nil, "info still reads")
    remote.call(HF, "set_paused", storage.a, false)
    remote.call(HF, "set_paused", storage.b, false)
  elseif e.tick == END then
    local a, b = info(storage.a), info(storage.b)
    local c, p = a.totals.consumed, a.totals.produced
    local made = p["coal/normal"] or 0
    check(made > 10, "A mined coal: " .. made .. " status " .. tostring(a.status))
    -- 3 burner drills: 0.25 coal/s each (mining speed 0.25, coal mining time 1).
    -- The ledger: coal burned per coal mined = 150 kW * surcharge / 0.25 per s / 4 MJ.
    local surcharge = 1 + settings.global["hyper-factory-energy-surcharge"].value / 100
    local per = 150000 * surcharge / 0.25 / 4e6
    local burned = (c["coal/normal"] or 0) - 0   -- fuel is the only coal consumed
    check(math.abs(burned / made - per) < 0.03 * per, string.format("coal burned per coal mined %.4f vs %.4f", burned / made, per))
    check((b.totals.produced["coal/normal"] or 0) > 0, "B (the compressed drill) mined coal, status " .. tostring(b.status))
    -- The hand-made line can be removed again; the drills go to the output port.
    check(remote.call(HF, "remove_line", storage.a, 1), "the line was removed")
    check(#info(storage.a).plan.steps == 0, "no steps left")
    check(info(storage.a).output.get_inventory(defines.inventory.chest).get_item_count("burner-mining-drill") == 3, "the three drills came back")
    say(string.format("RESULT mined=%.1f burned=%.3f per=%.4f (expected %.4f)", made, burned, burned / made, per))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
