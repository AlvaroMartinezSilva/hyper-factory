-- Factory Planner import (vanilla): gears in assembling machines 2 with speed modules and two beacons per
-- machine, fed by stone furnaces burning coal. The imported plan must match a native machine built the same way, ask for exactly the machines,
-- modules and beacons Factory Planner lists, leave nothing on the hidden surface, and produce once placed.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function find_all(el, name, out)
  out = out or {}
  if el.name:gsub("__%d+$", "") == name then out[#out + 1] = el end
  for _, child in pairs(el.children) do find_all(child, name, out) end
  return out
end
local function find(el, name) return find_all(el, name)[1] end
local function near(a, b, tol) return math.abs(a - b) <= tol * math.max(1, math.abs(b)) end

local SPEC = {
  product = "iron-gear-wheel", amount = 5, -- per second: 1.48 machines, so 2 are built
  lines = { {
    recipe = "iron-gear-wheel", machine = "assembling-machine-2",
    modules = { { name = "speed-module", count = 2 } },
    beacon = { name = "beacon", amount = 2, modules = { { name = "speed-module", count = 2 } } },
  }, {
    -- A furnace burning coal: picks its recipe by smelting on the hidden surface.
    recipe = "iron-plate", machine = "stone-furnace",
  } },
}

local function setup()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  game.forces.player.recipes["iron-gear-wheel"].enabled = true
  -- Native reference: the same machine, modules and two beacons.
  local m = assert(s.create_entity({ name = "assembling-machine-2", position = { -20.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  m.get_inventory(defines.inventory.crafter_modules).insert({ name = "speed-module", count = 2 })
  for _, x in ipairs({ -23.5, -17.5 }) do
    local b = assert(s.create_entity({ name = "beacon", position = { x, 0.5 }, force = "player" }))
    b.get_inventory(defines.inventory.beacon_modules).insert({ name = "speed-module", count = 2 })
  end
  storage.native = m
end

local function check_import(r)
  check(r.tags, "import failed: " .. serpent.line(r.errors))
  local plan, needs = r.tags.plan, r.tags.needs
  local fp = storage.fp_line
  local n = math.ceil(fp.machine.amount - 1e-6)
  check(#plan.steps == 2, "two steps, got " .. #plan.steps)
  local st, sf
  for _, x in ipairs(plan.steps) do if x.recipe == "iron-gear-wheel" then st = x elseif x.recipe == "iron-plate" then sf = x end end
  check(st and sf, "gear and plate steps")
  local nf = math.ceil(storage.fp_furnace.machine.amount - 1e-6)
  local furnace_speed = prototypes.entity["stone-furnace"].get_crafting_speed("normal")
  say(string.format("RESULT fp_furnaces=%.3f nf=%d speed=%.3f fuel=%s fuel_power=%.0f", storage.fp_furnace.machine.amount, nf, sf.speed, tostring(sf.fuel), sf.fuel_power))
  check(sf.count == nf and near(sf.speed, nf * furnace_speed, 1e-9), "furnace step scaled")
  check(sf.fuel == "coal" and near(sf.fuel_power, nf * prototypes.entity["stone-furnace"].energy_usage / prototypes.entity["stone-furnace"].burner_prototype.effectivity, 1e-9), "furnace burns coal")
  local native = storage.native.crafting_speed
  say(string.format("RESULT fp_machines=%.3f n=%d step_speed=%.4f native_speed=%.4f per_machine=%.4f",
    fp.machine.amount, n, st.speed, native, st.speed / n))
  check(st.recipe == "iron-gear-wheel" and st.count == n, "step count " .. st.count .. " vs " .. n)
  check(near(st.speed, n * native, 1e-9), "speed matches native machines")
  -- Factory Planner's machine count agrees with the native speed: products / (speed / energy) = machines.
  local made
  for _, p in ipairs(fp.products) do if p.proto.name == "iron-gear-wheel" then made = p.amount end end
  local per_machine_per_tick = native / prototypes.recipe["iron-gear-wheel"].energy / 60
  local ratio = made / (fp.machine.amount * per_machine_per_tick)
  say(string.format("RESULT fp_products=%.3f timescale_ticks=%.3f", made, ratio))
  check(near(ratio, 3600, 1e-3) or near(ratio, 60, 1e-3) or near(ratio, 216000, 1e-3), "FP rate agrees with native speed")
  local want = { ["assembling-machine-2"] = n, ["speed-module"] = 2 * n + 2 * 2 * n, ["beacon"] = 2 * n, ["stone-furnace"] = nf }
  local got = {}
  for _, c in ipairs(needs) do got[c.name] = (got[c.name] or 0) + c.count end
  for k, v in pairs(want) do check(got[k] == v, "needs " .. k .. " " .. tostring(got[k]) .. " vs " .. v) end
  check(plan.beacon_count == 2 * n and plan.machine_count == n + nf, "counts")
  check(#plan.contents == 0, "no scratch items in the plan")
  local scratch = game.surfaces["hyper-factory-scratch"]
  check(scratch and #scratch.find_entities() == 0, "hidden surface is empty")
  say("needs " .. serpent.line(needs))
end

local function place(tags)
  local s = game.surfaces.nauvis
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  s.create_entity({ name = "substation", position = { 20, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 23, 6 }, force = "player" })
  storage.src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  local inv = info.input.get_inventory(defines.inventory.chest)
  for _, c in ipairs(tags.needs) do inv.insert({ name = c.name, quality = c.quality, count = c.count }) end
  inv.insert({ name = "iron-ore", count = 400 })
  inv.insert({ name = "coal", count = 50 })
end

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 10 then
    setup()
    local p = assert(game.get_player(1), "test player")
    assert(remote.call("hyper-fp-helper", "create", p.index, SPEC))
    local fp = assert(remote.call("fp-interface", "export_current_factory", p.index))
    for _, l in ipairs(fp.top_floor.lines) do
      if l.recipe.proto.name == "iron-gear-wheel" then storage.fp_line = l else storage.fp_furnace = l end
    end
    check(storage.fp_line.machine.amount > 1, "plan needs several machines")
    local id, err = remote.call(HF, "import_fp", p.index)
    check(id, "import starts: " .. tostring(err))
    storage.job = id
  elseif storage.job and not storage.id then
    local r = remote.call(HF, "import_result", storage.job)
    if r then
      say("import finished at tick " .. e.tick)
      check_import(r)
      -- Resize the imported, beaconed gear line in the library: its own beacons and modules follow.
      local gi
      for i, st in ipairs(r.tags.plan.steps) do if st.recipe == "iron-gear-wheel" then gi = i end end
      local n = math.ceil(storage.fp_line.machine.amount - 1e-6)
      local v, err = remote.call(HF, "resize_line", "player", r.plan_id, gi, n + 1)
      check(v, "resize failed: " .. tostring(err))
      local p2 = remote.call(HF, "library_plan", "player", r.plan_id)
      local got = {}
      for _, c in ipairs(p2.escrow) do got[c.name] = (got[c.name] or 0) + c.count end
      check(got["assembling-machine-2"] == n + 1 and got["beacon"] == 2 * (n + 1) and got["speed-module"] == 6 * (n + 1)
        and p2.beacon_count == 2 * (n + 1) and p2.steps[gi].count == n + 1, "resized line equipment: " .. serpent.line(p2.escrow))
      say("resized gear line to " .. (n + 1) .. ": " .. serpent.line(p2.escrow))
      place(r.tags)
      storage.placed = e.tick
    elseif e.tick > 700 then
      error("ASSERT import did not finish")
    end
  elseif storage.placed and e.tick == storage.placed + 1200 then
    local info = remote.call(HF, "info", storage.id)
    local gears = info.totals.produced["iron-gear-wheel/normal"] or 0
    say(string.format("RESULT gears=%d status=%s escrow=%s", gears, tostring(info.status), serpent.line(info.escrow)))
    check(gears > 0, "the imported factory produces")
    check(info.needs == nil, "all machines taken")
    -- The same import from an empty building's window: its button imports, and the window comes back with the
    -- new plan offered to bind.
    local p = game.get_player(1)
    storage.empty = remote.call(HF, "place", 1, { 40.5, 0.5 }, "player", nil)
    p.teleport({ 40.5, 4.5 })
    p.selected = p.surface.find_entity("hyper-factory", { 40.5, 0.5 })
    remote.call(HF, "open_building", p.index)
    local btn = find(p.gui.screen["hyper_factory_panel"], "hyper_factory_import_fp")
    check(btn and btn.enabled, "the building window has an enabled Factory Planner import button")
    storage.plans_before = #remote.call(HF, "library", "player")
    remote.call(HF, "gui_click", btn, p.index)
    storage.clicked = e.tick
  elseif storage.clicked and e.tick > storage.clicked then
    local p = game.get_player(1)
    if #remote.call(HF, "library", "player") > storage.plans_before then
      local panel = p.gui.screen["hyper_factory_panel"]
      check(panel and panel.tags.factory == storage.empty, "the building's window came back after the import")
      check(not p.gui.screen["hyper_factory_management"], "the overview did not take over")
      local binds = find_all(panel, "hyper_factory_bind")
      check(#binds >= 2, "both imported plans are offered: " .. #binds)
      say("GUI import finished at tick " .. e.tick .. ", " .. #binds .. " plans offered")
      say("ASSERTIONS PASSED")
      script.finish_test(true)
    elseif e.tick > storage.clicked + 700 then
      error("ASSERT GUI import did not finish")
    end
  end
  if storage.src and storage.src.valid then storage.src.energy = 1e9 end
end)
