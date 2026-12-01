-- Factory Planner import with a mining line (Factory Planner's "impostor-<resource>" pseudo recipe): iron plates in
-- stone furnaces fed by burner mining drills on iron ore, both burning coal. The mining line must not be dropped: the
-- plan gets a drill step matching a native drill, asks for the drills, and once placed makes plates from coal alone.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, tol) return math.abs(a - b) <= tol * math.max(1, math.abs(b)) end

local SPEC = {
  product = "iron-plate", amount = 1,
  lines = {
    { recipe = "iron-plate", machine = "stone-furnace", fuel = "coal" },
    { recipe = "impostor-iron-ore", machine = "burner-mining-drill", fuel = "coal" },
  },
}

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 10 then
    local s = game.surfaces.nauvis
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
    -- Native reference drill on iron ore.
    for dx = -2, 2 do for dy = -2, 2 do s.create_entity({ name = "iron-ore", position = { -20 + dx, dy }, amount = 100000 }) end end
    storage.native = assert(s.create_entity({ name = "burner-mining-drill", position = { -20, 0 }, force = "player" }))
    local p = assert(game.get_player(1), "test player")
    assert(remote.call("hyper-fp-helper", "create", p.index, SPEC))
    local fp = assert(remote.call("fp-interface", "export_current_factory", p.index))
    for _, l in ipairs(fp.top_floor.lines) do
      if l.recipe.proto.name == "impostor-iron-ore" then storage.fp_drill = l.machine.amount else storage.fp_furnace = l.machine.amount end
    end
    check(storage.fp_drill and storage.fp_drill > 0, "Factory Planner has a mining line")
    local id, err = remote.call(HF, "import_fp", p.index)
    check(id, "import starts: " .. tostring(err))
    storage.job = id
  elseif storage.job and not storage.id then
    local r = remote.call(HF, "import_result", storage.job)
    if not r then
      if e.tick > 700 then error("ASSERT import did not finish") end
      return
    end
    check(r.tags, "import failed: " .. serpent.line(r.errors))
    local plan, needs = r.tags.plan, r.tags.needs
    local drill
    for _, st in ipairs(plan.steps) do if st.mining == "iron-ore" then drill = st end end
    check(drill, "the mining line is in the plan: " .. serpent.line(plan.steps))
    local nd = math.ceil(storage.fp_drill - 1e-6)
    local native_speed = storage.native.prototype.mining_speed
    say(string.format("RESULT fp_drills=%.3f nd=%d step_speed=%.4f native_speed=%.4f fuel=%s", storage.fp_drill, nd, drill.speed, native_speed, tostring(drill.fuel)))
    check(drill.count == nd and near(drill.speed, nd * native_speed, 1e-9), "drill step scaled like native drills")
    check(drill.fuel == "coal", "the drill burns coal")
    local got = {}
    for _, c in ipairs(needs) do got[c.name] = (got[c.name] or 0) + c.count end
    check(got["burner-mining-drill"] == nd, "needs the drills: " .. serpent.line(needs))
    check(not (r.tags.unsupported and #r.tags.unsupported > 0), "nothing left out: " .. serpent.line(r.tags.unsupported))
    local scratch = game.surfaces["hyper-factory-scratch"]
    check(scratch and #scratch.find_entities() == 0, "hidden surface is empty (ore removed too)")
    local s = game.surfaces.nauvis
    storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", r.tags)
    local info = remote.call(HF, "info", storage.id)
    local inv = info.input.get_inventory(defines.inventory.chest)
    for _, c in ipairs(needs) do inv.insert({ name = c.name, quality = c.quality, count = c.count }) end
    inv.insert({ name = "coal", count = 200 })
    storage.placed = e.tick
    say("needs " .. serpent.line(needs))
  elseif storage.placed and e.tick == storage.placed + 1800 then
    local info = remote.call(HF, "info", storage.id)
    local plates = info.totals.produced["iron-plate/normal"] or 0
    say(string.format("RESULT plates=%d status=%s", plates, tostring(info.status)))
    check(plates > 0, "plates made from mined ore and coal only")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
