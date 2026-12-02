-- Unit tests for mod/hyper-factory/scripts/engine.lua. Run with: tools/.venv/Scripts/python tests/run_lua_tests.py
local E = ENGINE
local T = {}

local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function ok(c, msg) if not c then error(msg or "assertion failed", 2) end end
local function step(rate, e, ingredients, products)
  local ings, prods = {}, {}
  for k, v in pairs(ingredients) do ings[#ings + 1] = { key = k, amount = v } end
  for k, v in pairs(products) do prods[#prods + 1] = { key = k, expected = v, max = math.ceil(v) } end
  table.sort(ings, function(a, b) return a.key < b.key end)
  table.sort(prods, function(a, b) return a.key < b.key end)
  return { rate = rate, energy_per_craft = e, ingredients = ings, products = prods }
end
local function compile(steps, internal, cap, drain)
  return { steps = steps, levels = E.levels(steps), internal = internal or {}, cap = cap or {}, drain = drain or 0 }
end
local function total(t) local s = 0 for _, v in pairs(t) do s = s + v end return s end

-- gear: 2 plate -> 1 gear ; belt: 1 gear + 1 plate -> 2 belt
local function chain(cap)
  return compile({
    step(1 / 30, 100, { plate = 2 }, { gear = 1 }),
    step(1 / 30, 100, { gear = 1, plate = 1 }, { belt = 2 }),
  }, { gear = true }, cap or { gear = 10, belt = 100 })
end

T["levels order producer before consumer"] = function()
  local c = chain()
  eq(#c.levels, 2); eq(c.levels[1][1], 1); eq(c.levels[2][1], 2)
end

T["cycle shares one level"] = function()
  local c = compile({ step(1, 0, { a = 1 }, { b = 1 }), step(1, 0, { b = 1 }, { a = 1 }) }, { a = true, b = true }, { a = 9, b = 9 })
  eq(#c.levels, 1); eq(#c.levels[1], 2)
end

T["full chain runs in one update and conserves items"] = function()
  local c = chain(); local s = E.new_state(c)
  local r = E.update(c, s, 60, { inputs = { plate = 100 }, energy = 1e9 })
  -- 60 ticks * 1/30 = 2 crafts each step
  eq(r.crafts[1], 2); eq(r.crafts[2], 2)
  eq(r.consumed_external.plate, 6); eq(s.pending.belt, 4); eq(s.pool.gear, nil)
  eq(r.energy, 400)
end

T["partial: missing second input keeps gears buffered for later"] = function()
  -- Plates for gears are present but the belt step's plate is consumed first? Use a separate key.
  local c = compile({
    step(1 / 30, 0, { plate = 2 }, { gear = 1 }),
    step(1 / 30, 0, { gear = 1, wire = 1 }, { belt = 2 }),
  }, { gear = true }, { gear = 10, belt = 100 })
  local s = E.new_state(c)
  local r = E.update(c, s, 60, { inputs = { plate = 4 }, energy = 0 })
  eq(r.crafts[1], 2); eq(r.crafts[2], nil); eq(s.pool.gear, 2, "gears stored")
  r = E.update(c, s, 60, { inputs = { wire = 5 }, energy = 0 })
  eq(r.crafts[2], 2, "belts later from stored gears"); eq(s.pool.gear, nil); eq(s.pending.belt, 4)
end

T["back-pressure: full internal buffer stops upstream"] = function()
  local c = compile({
    step(1, 0, { plate = 1 }, { gear = 1 }),
    step(1, 0, { gear = 1, wire = 1 }, { belt = 1 }),
  }, { gear = true }, { gear = 3, belt = 100 })
  local s = E.new_state(c)
  local r = E.update(c, s, 10, { inputs = { plate = 100 }, energy = 0 })
  eq(r.crafts[1], 3); eq(s.pool.gear, 3); eq(r.consumed_external.plate, 3, "only what fits is consumed")
end

T["back-pressure: pending output cap blocks"] = function()
  local c = compile({ step(1, 0, { plate = 1 }, { gear = 1 }) }, {}, { gear = 5 })
  local s = E.new_state(c)
  E.update(c, s, 10, { inputs = { plate = 100 }, energy = 0 })
  eq(s.pending.gear, 5)
  local r = E.update(c, s, 10, { inputs = { plate = 95 }, energy = 0 })
  eq(r.crafts[1], nil, "blocked while output full")
  E.flush(s, function(k, n) return 2 end)
  r = E.update(c, s, 10, { inputs = { plate = 95 }, energy = 0 })
  eq(r.crafts[1], 2)
end

T["parallel lines: starving line does not stall the other"] = function()
  local c = compile({ step(1, 0, { ore = 1 }, { plate = 1 }), step(1, 0, { sand = 1 }, { glass = 1 }) }, {}, { plate = 100, glass = 100 })
  local s = E.new_state(c)
  local r = E.update(c, s, 10, { inputs = { ore = 10 }, energy = 0 })
  eq(r.crafts[1], 10); eq(r.crafts[2], nil)
end

T["shared input is split proportionally to demand"] = function()
  local c = compile({ step(3, 0, { plate = 1 }, { a = 1 }), step(1, 0, { plate = 1 }, { b = 1 }) }, {}, { a = 1000, b = 1000 })
  local s = E.new_state(c)
  local r = E.update(c, s, 10, { inputs = { plate = 20 }, energy = 0 }) -- demand 30 vs 10, only 20
  eq(r.crafts[1], 15); eq(r.crafts[2], 5)
end

T["whole crafts only, partial work kept"] = function()
  local c = compile({ step(0.25, 40, { plate = 1 }, { gear = 1 }) }, {}, { gear = 100 })
  local s = E.new_state(c)
  local r = E.update(c, s, 3, { inputs = { plate = 10 }, energy = 1e9 })
  eq(r.crafts[1], nil); ok(math.abs(s.progress[1] - 0.75) < 1e-9); eq(r.energy, 30)
  r = E.update(c, s, 1, { inputs = { plate = 10 }, energy = 1e9 })
  eq(r.crafts[1], 1); eq(r.energy, 10)
end

T["starved step does not bank time"] = function()
  local c = compile({ step(1, 0, { plate = 1 }, { gear = 1 }) }, {}, { gear = 100 })
  local s = E.new_state(c)
  E.update(c, s, 50, { inputs = {}, energy = 0 })
  local r = E.update(c, s, 1, { inputs = { plate = 100 }, energy = 0 })
  eq(r.crafts[1], 1, "no burst after starvation")
end

T["energy shortage slows all steps equally and never overdraws"] = function()
  local c = compile({ step(1, 10, { a = 1 }, { x = 1 }), step(1, 10, { b = 1 }, { y = 1 }) }, {}, { x = 1e6, y = 1e6 }, 1)
  local s = E.new_state(c)
  local r = E.update(c, s, 10, { inputs = { a = 100, b = 100 }, energy = 110 }) -- drain 10 + work 200 wanted
  ok(r.energy <= 110 + 1e-9, "no overdraw"); eq(r.crafts[1], 5); eq(r.crafts[2], 5)
  ok(math.abs(r.satisfaction - 0.5) < 1e-9)
end

T["no energy, no work"] = function()
  local c = compile({ step(1, 10, { a = 1 }, { x = 1 }) }, {}, { x = 100 }, 1)
  local s = E.new_state(c)
  local r = E.update(c, s, 10, { inputs = { a = 100 }, energy = 5 })
  eq(r.crafts[1], nil); eq(r.energy, 5); eq(r.satisfaction, 0)
end

T["unseeded cycle cannot start, seeded cycle runs"] = function()
  local c = compile({ step(1, 0, { seed = 1, food = 1 }, { seed = 2 }) }, { seed = true }, { seed = 5 })
  local s = E.new_state(c)
  local r = E.update(c, s, 5, { inputs = { food = 10 }, energy = 0 })
  eq(r.crafts[1], nil, "no free seed")
  s.pool.seed = 1
  r = E.update(c, s, 5, { inputs = { food = 10 }, energy = 0 })
  ok((r.crafts[1] or 0) >= 1); ok(s.pool.seed <= 5)
end

T["probabilistic output: deterministic fractional carry, exact mean"] = function()
  local c = compile({ step(1, 0, { a = 1 }, { x = 0.3 }) }, {}, { x = 1e6 })
  local s = E.new_state(c)
  local made = 0
  for _ = 1, 100 do
    local r = E.update(c, s, 1, { inputs = { a = 1 }, energy = 0 })
    made = made + (r.produced.x or 0)
  end
  eq(made, 30)
end

T["determinism: same state and inputs give identical results"] = function()
  local function run()
    local c = chain(); local s = E.new_state(c); local log = {}
    for i = 1, 50 do
      local r = E.update(c, s, 7, { inputs = { plate = (i * 37) % 11 }, energy = (i * 53) % 900 })
      log[#log + 1] = tostring(r.crafts[1]) .. "/" .. tostring(r.crafts[2]) .. "/" .. tostring(r.energy)
      E.flush(s, function(_, n) return math.min(n, 3) end)
    end
    return table.concat(log, ";")
  end
  eq(run(), run())
end

T["conservation over a long random run"] = function()
  local c = chain({ gear = 7, belt = 20 }); local s = E.new_state(c)
  local fed, used_plate, gears_made, gears_used, belts_made, flushed = 0, 0, 0, 0, 0, 0
  local seed = 12345
  local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n end
  local stock = 0
  for _ = 1, 500 do
    local add = rnd(6); stock = stock + add; fed = fed + add
    local r = E.update(c, s, 1 + rnd(40), { inputs = { plate = stock }, energy = rnd(1000) })
    local take = r.consumed_external.plate or 0
    ok(take <= stock, "consumed more than available"); stock = stock - take; used_plate = used_plate + take
    gears_made = gears_made + (r.produced.gear or 0); belts_made = belts_made + (r.produced.belt or 0)
    gears_used = gears_used + (r.crafts[2] or 0)
    local moved = E.flush(s, function(_, n) local m = math.min(n, rnd(5)); return m end)
    flushed = flushed + total(moved)
    for _, v in pairs(s.pool) do ok(v >= 0, "negative pool") end
  end
  eq(used_plate, 2 * gears_made + gears_used, "plates match recipes")
  eq(gears_made - gears_used, s.pool.gear or 0, "gear ledger")
  eq(belts_made, flushed + (s.pending.belt or 0), "belt ledger")
  eq(belts_made, 2 * gears_used)
  eq(fed, used_plate + stock)
end

T["long craft completes although one update never holds a whole craft of energy"] = function()
  -- 600-tick craft, 6000 J per craft; each 60-tick update brings 700 J (enough for its 600 J of work).
  local c = compile({ step(1 / 600, 6000, { a = 1 }, { b = 1 }) }, {}, { b = 10 })
  local s = E.new_state(c)
  local crafts, energy = 0, 0
  for _ = 1, 10 do
    local r = E.update(c, s, 60, { inputs = { a = 5 }, energy = 700 })
    crafts = crafts + (r.crafts[1] or 0); energy = energy + r.energy
  end
  eq(crafts, 1, "one craft after 600 ticks")
  ok(math.abs(energy - 6000) < 1e-6, "energy paid once per craft, got " .. energy)
end

T["machines of an idle line are lent to the line of the same group that has work"] = function()
  local a = step(1 / 30, 0, { a = 1 }, { x = 1 }); a.count = 1
  local b = step(1 / 30, 0, { b = 1 }, { y = 1 }); b.count = 1
  local c = compile({ a, b }, {}, { x = 100, y = 100 })
  c.groups = { { 1, 2 } }
  local s = E.new_state(c)
  local r
  for _ = 1, 4 do r = E.update(c, s, 60, { inputs = { a = 100 }, energy = 0 }) end
  eq(r.crafts[1], 4, "line A runs on both machines (2 crafts alone, 4 with B's machine)")
  eq(r.crafts[2], nil)
  -- B gets work again: it takes its machine back within a few updates, the group never exceeds its 2 machines.
  local ca, cb
  for _ = 1, 6 do
    r = E.update(c, s, 60, { inputs = { a = 100, b = 100 }, energy = 0 })
    ca, cb = r.crafts[1] or 0, r.crafts[2] or 0
  end
  ok(ca + cb <= 4 and cb >= 2, "both lines busy: " .. ca .. " + " .. cb)
end

local names = {}
for k in pairs(T) do names[#names + 1] = k end
table.sort(names)
local failed = 0
for _, n in ipairs(names) do
  local okc, err = pcall(T[n])
  if okc then print("PASS " .. n) else failed = failed + 1; print("FAIL " .. n .. ": " .. tostring(err)) end
end
print(string.format("%d tests, %d failed", #names, failed))
return failed
