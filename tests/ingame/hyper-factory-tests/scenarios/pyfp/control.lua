-- Factory Planner import (Pyanodons), several points in one run (loading Py is the slow part):
--   1. breeder: numal-mk02 in rc-mk01 with its numal creature module; Py hidden TURD beacons are not in
--      Factory Planner's export, so the plan must match a native machine built the same way;
--   2. fluid fuel: a glassworks recipe (the machine burns a fuel fluid);
--   3. heat: Py's electric furnace runs on heat and picks its recipe by smelting.
-- Each line is checked on its own; the scratch surface must end empty and the plan must be placeable.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, tol) return math.abs(a - b) <= tol * math.max(1, math.abs(b)) end

-- Visible recipes of a machine, sorted, optionally only item ingredients (furnaces pick recipes from items).
local function recipes_of(machine, items_only)
  local proto = prototypes.entity[machine]
  local names = {}
  for name, r in pairs(prototypes.recipe) do
    local ok = false
    for _, c in pairs(r.categories or {}) do if proto.crafting_categories[c] then ok = true end end
    if ok and not r.hidden and #r.ingredients > 0 and #r.products > 0 then
      for _, ing in pairs(r.ingredients) do
        if items_only and ing.type ~= "item" then ok = false end
        -- Factory Planner leaves lines with a temperature range unsolved (0 machines).
        if ing.minimum_temperature or ing.maximum_temperature then ok = false end
      end
      if ok then names[#names + 1] = name end
    end
  end
  table.sort(names)
  return names
end

local function pick_recipe(machine, items_only) return recipes_of(machine, items_only)[1] end

-- First recipe Factory Planner solves with machines (some lines come out at 0 machines; logged).
local function pick_solved(p, machine, fuel)
  for i, recipe in ipairs(recipes_of(machine)) do
    if i > 15 then break end
    local pr = prototypes.recipe[recipe].products[1]
    remote.call("hyper-fp-helper", "create", p.index, { products = { { name = pr.name, type = pr.type, amount = 1 } },
      lines = { { recipe = recipe, machine = machine, fuel = fuel } } })
    local fp = remote.call("fp-interface", "export_current_factory", p.index)
    local amount = fp.top_floor.lines[1].machine.amount
    if amount > 0 then return recipe end
    say("Factory Planner gives 0 machines for " .. recipe .. " in " .. machine)
  end
end

local function first_product(recipe)
  local p = prototypes.recipe[recipe].products[1]
  return p.name, p.type
end

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 10 then
    local s = game.surfaces.nauvis
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
    local p = assert(game.get_player(1), "test player")
    p.force.research_all_technologies()
    -- Native reference, built like a player would (raise_built lets Py apply its hidden beacons).
    local m = assert(s.create_entity({ name = "rc-mk01", position = { -20.5, 0.5 }, force = p.force, raise_built = true }))
    m.set_recipe("numal-mk02")
    m.get_inventory(defines.inventory.crafter_modules).insert({ name = "numal", count = 1 })
    storage.native = m
    local per_machine = m.crafting_speed / prototypes.recipe["numal-mk02"].energy * 0.005 -- per second
    local glass = assert(pick_solved(p, "glassworks-mk01", "natural-gas"), "no glassworks recipe Factory Planner solves")
    local heat = assert(pick_recipe("electric-furnace", true), "no electric furnace recipe")
    check(prototypes.entity["electric-furnace"].heat_energy_source_prototype, "electric furnace is a heat machine in Py")
    local gp, gt = first_product(glass)
    local hp, ht = first_product(heat)
    storage.glass, storage.heat = glass, heat
    say("lines: numal-mk02, " .. glass .. " (" .. gp .. "), " .. heat .. " (" .. hp .. ")")
    assert(remote.call("hyper-fp-helper", "create", p.index, {
      products = { { name = "numal-mk02", amount = per_machine * 1.5 },
                   { name = gp, type = gt, amount = 1 },
                   { name = hp, type = ht, amount = 1 } },
      lines = { { recipe = "numal-mk02", machine = "rc-mk01", modules = { { name = "numal", count = 1 } } },
                { recipe = glass, machine = "glassworks-mk01", fuel = "natural-gas" },
                { recipe = heat, machine = "electric-furnace" } },
    }))
    local fp = assert(remote.call("fp-interface", "export_current_factory", p.index))
    storage.fp = {}
    for _, l in ipairs(fp.top_floor.lines) do
      storage.fp[l.recipe.proto.name] = l
      say(string.format("FP line %s: %.3f x %s, fuel %s", l.recipe.proto.name, l.machine.amount, l.machine.proto.name,
        l.machine.fuel and l.machine.fuel.proto.name or "none"))
    end
    local id, err = remote.call(HF, "import_fp", p.index)
    check(id, "import starts: " .. tostring(err))
    storage.job = id
  elseif storage.job then
    local r = remote.call(HF, "import_result", storage.job)
    if not r then
      if e.tick > 700 then error("ASSERT import did not finish") end
      return
    end
    say("import finished at tick " .. e.tick)
    check(r.tags, "import failed: " .. serpent.line(r.errors))
    local plan, needs = r.tags.plan, r.tags.needs
    local steps = {}
    for _, st in ipairs(plan.steps) do steps[st.recipe] = st end
    local got = {}
    for _, c in ipairs(needs) do got[c.name] = (got[c.name] or 0) + c.count end

    -- 1. Breeder with creature module and Py hidden beacons.
    local st, fl = steps["numal-mk02"], storage.fp["numal-mk02"]
    local n = math.ceil(fl.machine.amount - 1e-6)
    local native = storage.native
    say(string.format("RESULT breeder fp=%.3f n=%d speed=%.5f native=%.5f", fl.machine.amount, n, st.speed, native.crafting_speed))
    check(st.count == n and near(st.speed, n * native.crafting_speed, 1e-9), "breeder speed matches native")
    check(near(st.productivity, native.productivity_bonus or 0, 1e-9), "breeder productivity matches native")
    check(got["rc-mk01"] == n and got["numal"] == n, "breeder needs machines and creature modules")

    -- 2. Fluid fuel.
    local sg, fg = steps[storage.glass], storage.fp[storage.glass]
    check(sg, "glassworks step")
    local ng = math.ceil(fg.machine.amount - 1e-6)
    say(string.format("RESULT glass fp=%.3f n=%d fuel=%s fuel_power=%.0f", fg.machine.amount, ng, tostring(sg.fuel_fluid), sg.fuel_power))
    check(sg.count == ng and sg.fuel_fluid and sg.fuel_power > 0, "glassworks burns a fuel fluid")
    check(got["glassworks-mk01"] == ng, "glassworks needed")

    -- 3. Heat.
    local sh, fh = steps[storage.heat], storage.fp[storage.heat]
    check(sh, "heat step")
    local nh = math.ceil(fh.machine.amount - 1e-6)
    local usage = prototypes.entity["electric-furnace"].energy_usage
    say(string.format("RESULT heat fp=%.3f n=%d heat_power=%.0f usage=%.0f", fh.machine.amount, nh, sh.heat_power or 0, usage))
    check(sh.count == nh and near(sh.heat_power or 0, nh * usage * (1 + sh.consumption), 1e-9), "heat furnace energy scaled")
    check(got["electric-furnace"] == nh, "electric furnaces needed")

    local scratch = game.surfaces["hyper-factory-scratch"]
    check(scratch and #scratch.find_entities() == 0, "hidden surface is empty")
    local id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", r.tags)
    local info = remote.call(HF, "info", id)
    check(info and info.needs and #info.needs > 0, "placed factory waits for its machines")
    check(info.heat, "placed factory has a heat port")
    say("needs " .. serpent.line(needs))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
