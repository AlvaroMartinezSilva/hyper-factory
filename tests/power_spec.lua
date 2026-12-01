-- Unit tests for the energy accounting of factories with generators (engine.lua) and the daylight model (solar.lua).
local E, S = ENGINE, SOLAR
local T = {}

local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function near(a, b, msg, tol) if math.abs(a - b) > (tol or 1e-6) then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function ok(c, msg) if not c then error(msg or "assertion failed", 2) end end

local function step(rate, e, ingredients, products, joules)
  local ings, prods = {}, {}
  for k, v in pairs(ingredients) do ings[#ings + 1] = { key = k, amount = v } end
  for k, v in pairs(products) do prods[#prods + 1] = { key = k, expected = v, max = math.ceil(v), fluid = (k:sub(1, 5) == "steam") or nil } end
  table.sort(ings, function(a, b) return a.key < b.key end)
  table.sort(prods, function(a, b) return a.key < b.key end)
  return { rate = rate, energy_per_craft = e, ingredients = ings, products = prods, joules = joules }
end

-- A consumer that always has work: 1 craft per tick, 10 J each (600 J per 60-tick update), ore from outside.
-- Optional generators like a real chain: the boiler burns 0.5 coal and 1 water per tick for 1 steam, the turbine
-- burns 1 steam per tick for 100 J.
local function factory(opts)
  opts = opts or {}
  local steps = { step(1, 10, { ore = 1 }, { plate = 1 }) }
  local power
  if opts.chain then
    steps[2] = step(opts.chain, 0, { coal = 0.5, water = 1 }, { steam = 1 })
    steps[3] = step(opts.chain, 0, { steam = 1 }, {}, 100)
    power = { levels = { { 2 }, { 3 } }, chain = 100 * opts.chain, slack = 2 * 100 * opts.chain,
              reserve_cap = 2 * 100 * opts.chain + (opts.capacity or 0),
              charge_per_tick = opts.rate or 0, discharge_per_tick = opts.rate or 0, free = {} }
  elseif opts.free then
    power = { levels = {}, chain = 0, slack = 100, reserve_cap = 100 + (opts.capacity or 0),
              charge_per_tick = opts.rate or 0, discharge_per_tick = opts.rate or 0, free = {} }
  end
  return { steps = steps, levels = { { 1 } }, internal = { steam = true }, cap = { plate = 1e6, steam = 1e6 }, drain = 0, power = power }
end

-- energy in = energy used + change of reserve + lost
local function conserved(r, before, after, free)
  local lhs = r.energy_grid + (free or 0) + r.generated + before
  local rhs = r.energy + after + r.energy_lost
  near(lhs, rhs, "energy conservation", 1e-6)
end

T["solar covers the load, nothing is taken from the grid"] = function()
  local c = factory({ free = true }); local s = E.new_state(c)
  local r = E.update(c, s, 60, { inputs = { ore = 1000 }, energy = 1e6, free = 5000 })
  eq(r.energy, 600); eq(r.energy_grid, 0); eq(r.free_used, 600)
  conserved(r, 0, s.reserve, 5000)
end

T["solar short of the load: the grid pays the rest"] = function()
  local c = factory({ free = true }); local s = E.new_state(c)
  local r = E.update(c, s, 60, { inputs = { ore = 1000 }, energy = 1e6, free = 200 })
  eq(r.energy, 600); near(r.energy_grid, 400); eq(r.satisfaction, 1)
  conserved(r, 0, s.reserve, 200)
end

T["surplus solar charges accumulators and discharges at night"] = function()
  local c = factory({ free = true, capacity = 50000, rate = 100 }); local s = E.new_state(c)
  -- day: lots of free energy; the flow limit 100 J/tick plus slack 100 charges 6100 J per 60 ticks
  local r = E.update(c, s, 60, { inputs = { ore = 1000 }, energy = 0, free = 10000 })
  eq(r.energy_grid, 0)
  near(s.reserve, 6100, "reserve after charging")
  conserved(r, 0, s.reserve, 10000)
  -- night: no free energy; the reserve pays
  local before = s.reserve
  r = E.update(c, s, 60, { inputs = { ore = 1000 }, energy = 1e6, free = 0 })
  near(r.reserve_used, 600); eq(r.energy_grid, 0)
  near(s.reserve, before - 600)
  conserved(r, before, s.reserve, 0)
end

T["reserve never exceeds capacity and the rest is lost"] = function()
  local c = factory({ free = true, capacity = 1000, rate = 1e9 }); local s = E.new_state(c)
  for _ = 1, 5 do
    local before = s.reserve
    local r = E.update(c, s, 60, { inputs = { ore = 1000 }, energy = 0, free = 100000 })
    ok(s.reserve <= c.power.reserve_cap + 1e-9, "reserve over capacity")
    conserved(r, before, s.reserve, 100000)
  end
  ok(s.reserve > 0)
end

T["generators burn only what the consumers need"] = function()
  local c = factory({ chain = 10 }); local s = E.new_state(c)
  -- consumer need 600 J; chain at full power makes 10 * 100 J * 60 ticks = 60000 J, so it runs at 1 %
  local r = E.update(c, s, 60, { inputs = { ore = 1000, coal = 1000, water = 1000 }, energy = 0, free = 0 })
  eq(r.energy_grid, 0, "no grid needed")
  eq(r.satisfaction, 1)
  ok(r.generated >= 600 - 1e-9, "at least the need")
  ok(r.generated < 600 + 1000 + 1e-9, "no more than one craft of each turbine beyond the need")
  near(r.consumed.coal, 0.5 * r.crafts[2], "coal per boiler craft")
  eq(r.crafts[2], r.crafts[3], "boiler and turbine run together")
  conserved(r, 0, s.reserve, 0)
end

T["generators idle when the consumers cannot work"] = function()
  local c = factory({ chain = 10 }); local s = E.new_state(c)
  local r = E.update(c, s, 60, { inputs = { coal = 1000, water = 1000 }, energy = 0, free = 0 })  -- no ore
  eq(r.generated, 0, "nothing generated for work that cannot happen")
  eq(r.consumed.coal, nil, "no fuel burned")
end

T["grid tops up generators that are too small"] = function()
  local c = factory({ chain = 1 }); local s = E.new_state(c)
  c.steps[1] = step(20, 10, { ore = 1 }, { plate = 1 })  -- needs 12000 J per update; one turbine makes 6000 J
  local r = E.update(c, s, 60, { inputs = { ore = 100000, coal = 1000, water = 1000 }, energy = 1e6, free = 0 })
  near(r.generated, 6000, "full turbine")
  near(r.energy_grid, 6000, "grid pays the rest")
  eq(r.satisfaction, 1)
  conserved(r, 0, s.reserve, 0)
end

T["no fuel, no generation: satisfaction falls to what the grid gives"] = function()
  local c = factory({ chain = 10 }); local s = E.new_state(c)
  local r = E.update(c, s, 60, { inputs = { ore = 1000, water = 1000 }, energy = 300, free = 0 })   -- no coal
  eq(r.generated, 0)
  near(r.satisfaction, 0.5)
  near(r.energy, 300)
end

T["conservation over many updates with mixed sources"] = function()
  local c = factory({ chain = 2, capacity = 20000, rate = 50 }); local s = E.new_state(c)
  local grid_total, free_total, gen_total, used_total, lost_total = 0, 0, 0, 0, 0
  for i = 1, 60 do
    local free = (i % 7) * 400
    local r = E.update(c, s, 60, { inputs = { ore = 30, coal = 50, water = 500 }, energy = (i % 3) * 200, free = free })
    grid_total = grid_total + r.energy_grid; free_total = free_total + free; gen_total = gen_total + r.generated
    used_total = used_total + r.energy; lost_total = lost_total + r.energy_lost
  end
  near(grid_total + free_total + gen_total, used_total + s.reserve + lost_total, "total energy in == used + stored + lost", 1e-6)
end

T["factories without generators behave as before"] = function()
  local c = factory(); local s = E.new_state(c)
  local r = E.update(c, s, 60, { inputs = { ore = 1000 }, energy = 1e6 })
  eq(r.energy, 600); eq(r.energy_grid, 600); eq(r.generated, 0)
end

local DAY = { dusk = 0.25, evening = 0.45, morning = 0.55, dawn = 0.75 }

T["light follows the measured solar curve"] = function()
  -- measured on real panels at these times of day: 1000 / 750 / 500 / 250 / 0 J/tick out of 1000
  near(S.light(0, DAY), 1); near(S.light(0.25, DAY), 1)
  near(S.light(0.30, DAY), 0.75); near(S.light(0.35, DAY), 0.5); near(S.light(0.40, DAY), 0.25)
  near(S.light(0.45, DAY), 0); near(S.light(0.5, DAY), 0); near(S.light(0.55, DAY), 0)
  near(S.light(0.60, DAY), 0.25); near(S.light(0.65, DAY), 0.5); near(S.light(0.70, DAY), 0.75); near(S.light(0.75, DAY), 1)
end

T["mean light over an interval is exact"] = function()
  -- a whole day: 0.5 of it at full light, two ramps of 0.2 that average 0.5, 0.1 of night
  near(S.average(0, 1, DAY), 0.5 + 0.2 * 0.5 * 2, "whole day", 1e-9)
  near(S.average(0.3, 0.1, DAY), 0.5, "ramp 0.30-0.40 goes 0.75 to 0.25", 1e-9)
  near(S.average(0.9, 0.2, DAY), 1, "across the end of the day", 1e-9)
  near(S.average(0.40, 0.2, DAY), (0.05 * 0.125 + 0.1 * 0 + 0.05 * 0.125) / 0.2, "across the night", 1e-9)
end

T["performance mixes night and day values"] = function()
  near(S.factor(1, 1, 1, 0), 1); near(S.factor(1, 0, 1, 0), 0)
  near(S.factor(0.6, 0.3, 1, 1), 0.6, "wind turbines ignore light")
  near(S.factor(0.5, 0.5, 1, 0.2), 0.5 * 0.6)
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
