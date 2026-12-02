-- Hyper Factory simulation engine.
-- Pure Lua (5.2 compatible), no Factorio API, so it can be unit-tested outside the game.
--
-- Model (docs/DECISIONS.md ADR-007): a compressed factory is a set of steps (one per recipe group)
-- connected through bounded internal buffers. Each update advances every step by `dt` ticks:
--   * only whole crafts consume ingredients and create products;
--   * partial work is kept per step, like a native machine's progress bar;
--   * steps run in dependency levels, so intermediates made this update can feed later steps;
--   * steps that compete for the same item share it proportionally to demand (deterministic);
--   * a full buffer blocks the producing step (back-pressure);
--   * when energy is short every step slows by the same satisfaction ratio, like a native network.
-- Nothing is created without paid ingredients and energy. All counts are integers.

local E = {}

local floor, min, max = math.floor, math.min, math.max
local EPS = 1e-9

--- Compiled factory (produced by the compiler, immutable at runtime):
-- {
--   steps  = { [i] = { rate = crafts per tick at full power, energy_per_craft = J,
--                      ingredients = { {key=, amount=} ... },
--                      products    = { {key=, expected=, max=} ... } } },
--   levels = { { step indices } ... }   -- dependency order; a cycle shares one level
--   drain  = J per tick consumed regardless of work (machine drain, beacons),
--   internal = { [key] = true }        -- items produced and consumed inside the factory
--   cap    = { [key] = max units held } -- internal buffer and pending-output limits
--   power  = optional, factories with generators (docs/ENERGY_ENGINE.md):
--            { levels = { {step indices} ... }  -- generator steps (boilers, turbines ...), run before consumers
--              chain = J per tick of the generator steps at full power,
--              reserve_cap = J the internal reserve holds (accumulators plus a small slack),
--              charge_per_tick, discharge_per_tick = accumulator flow limits, slack = J of rounding slack }
--   A generator step has `joules` per craft; a craft is one tick of the entity at full power, so
--   rate = number of entities. Generators run only for the energy the consumers need (see E.update).
-- }
--- Mutable state (persisted in `storage`):
-- { progress = { [i] = 0..1 }, frac = { [i] = { [key] = 0..1 } }, pool = { [key] = n }, pending = { [key] = n } }

function E.new_state(compiled)
  local s = { progress = {}, frac = {}, pool = {}, pending = {}, reserve = 0 }
  for i = 1, #compiled.steps do
    s.progress[i] = 0
    s.frac[i] = {}
  end
  return s
end

local function get(t, k) return t[k] or 0 end

local function add(t, k, n)
  if n ~= 0 then
    local v = (t[k] or 0) + n
    -- Fluid amounts are floats: drop rounding residue so empty buffers stay empty.
    if v > -1e-9 and v < 1e-9 then t[k] = nil else t[k] = v end
  end
end

-- Free space for a product key: internal items go to the pool, everything else to pending output.
local function room(compiled, state, key)
  local cap = compiled.cap[key] or 0
  local held = compiled.internal[key] and get(state.pool, key) or get(state.pending, key)
  -- A surplus item made inside overflows to the output (E.update), so the pending output's room counts too.
  if compiled.spill and compiled.spill[key] then
    -- The pending side may carry a player's limit on what the output holds (compiled.cap_out, set by the caller).
    local out_cap = compiled.cap_out and compiled.cap_out[key] or cap
    return max(0, cap - held) + max(0, out_cap - get(state.pending, key))
  end
  return max(0, cap - held)
end

-- One level of steps. `avail` holds what can still be consumed (internal pool + external snapshot).
-- round_up: generator levels round their craft count up, so whole crafts never leave the need uncovered;
-- the surplus (under one craft per step) lands in the reserve slack and is used next update.
local function run_level(compiled, state, level, dt, f, avail, budget, result, round_up)
  local steps = compiled.steps
  local want, crafts, can_start = {}, {}, {}

  -- 1. What each step could do this update if nothing else limited it.
  for _, i in ipairs(level) do
    local st = steps[i]
    local rate = st.rate * (state.share and state.share[i] or 1)   -- shared machines: see E.rebalance
    local w = floor(state.progress[i] + rate * dt * f + EPS)
    if round_up and f < 1 then w = math.ceil(state.progress[i] + rate * dt * f - EPS) end
    -- A step only works towards a craft it could finish: the ingredients and the room for one craft are there,
    -- like a native machine that starts a craft only with its ingredients in and its output not full.
    local ok = true
    for _, ing in ipairs(st.ingredients) do
      if get(avail, ing.key) + EPS < ing.amount then ok = false break end
    end
    -- Back-pressure: never start crafts whose results cannot be stored.
    for _, p in ipairs(st.products) do
      if p.max > 0 then
        local r = floor(room(compiled, state, p.key) / p.max)
        w = min(w, r)
        if r < 1 then ok = false end
      end
    end
    -- Steps the caller holds back (labs whose packs do not match the current research): they keep their packs.
    if state.blocked and state.blocked[i] then ok = false; w = 0 end
    can_start[i] = ok
    want[i] = max(0, w)
  end

  -- 2. Proportional allocation of every contested ingredient.
  local demand = {}
  for _, i in ipairs(level) do
    for _, ing in ipairs(steps[i].ingredients) do add(demand, ing.key, want[i] * ing.amount) end
  end
  for _, i in ipairs(level) do
    local c = want[i]
    for _, ing in ipairs(steps[i].ingredients) do
      local d, a = get(demand, ing.key), get(avail, ing.key)
      if d > a then
        local share = floor(a * (want[i] * ing.amount) / d)
        c = min(c, floor(share / ing.amount))
      end
    end
    crafts[i] = c
  end
  -- Reserve the allocated amounts, then give leftovers out in fixed step order.
  local left = {}
  for k, v in pairs(avail) do left[k] = v end
  for _, i in ipairs(level) do
    for _, ing in ipairs(steps[i].ingredients) do add(left, ing.key, -crafts[i] * ing.amount) end
  end
  for _, i in ipairs(level) do
    while crafts[i] < want[i] do
      local ok = true
      for _, ing in ipairs(steps[i].ingredients) do
        if get(left, ing.key) < ing.amount then ok = false break end
      end
      if not ok then break end
      for _, ing in ipairs(steps[i].ingredients) do add(left, ing.key, -ing.amount) end
      crafts[i] = crafts[i] + 1
    end
  end

  -- What held each step back before energy: its ingredients or output room (E.rebalance lends the machines of such a step).
  if compiled.groups then
    state.limit = state.limit or {}
    for _, i in ipairs(level) do state.limit[i] = (not can_start[i]) or crafts[i] < want[i] end
  end

  -- 3. Energy: only the work not yet paid for needs energy now. Progress carried from earlier updates was
  -- already paid, so a long craft (minutes, more energy than one update brings) still completes.
  for _, i in ipairs(level) do
    local e = steps[i].energy_per_craft
    if e > 0 then crafts[i] = min(crafts[i], floor(budget.left / e + state.progress[i] + EPS)) end
    if crafts[i] < 0 then crafts[i] = 0 end
  end

  -- 4. Commit.
  for _, i in ipairs(level) do
    local st, n = steps[i], crafts[i]
    local old = state.progress[i]
    local rate = st.rate * (state.share and state.share[i] or 1)
    local full = old + rate * dt * f
    local advance
    if n >= want[i] and n == floor(full + EPS) and (n > 0 or can_start[i]) then
      state.progress[i] = max(0, full - n)        -- unconstrained: keep partial work
      advance = rate * dt * f
    else
      state.progress[i] = (n > 0) and 0 or old     -- constrained: no banked time
      advance = n + state.progress[i] - old
    end
    if advance < 0 then advance = 0 end
    local energy = min(budget.left, advance * st.energy_per_craft)
    budget.left = budget.left - energy
    result.energy = result.energy + energy
    if n > 0 then
      result.crafts[i] = (result.crafts[i] or 0) + n
      if st.joules then result.generated = result.generated + n * st.joules end
      for _, ing in ipairs(st.ingredients) do
        local need = n * ing.amount
        add(avail, ing.key, -need)
        add(result.consumed, ing.key, need)
        if compiled.internal[ing.key] then
          local from_pool = min(get(state.pool, ing.key), need)
          add(state.pool, ing.key, -from_pool)
          need = need - from_pool
        end
        if need > 0 then add(result.consumed_external, ing.key, need) end
      end
      local fr = state.frac[i]
      for _, p in ipairs(st.products) do
        local exact = n * p.expected + (fr[p.key] or 0)
        -- Fluids are continuous amounts; items come out whole with a deterministic fractional carry.
        local whole = p.fluid and exact or floor(exact + EPS)
        fr[p.key] = max(0, exact - whole)
        if whole > 0 then
          add(result.produced, p.key, whole)
          if compiled.internal[p.key] then
            local keep = whole
            if compiled.spill and compiled.spill[p.key] then
              -- Whole items only: the pool holds fractional fuel left after burning.
              keep = min(whole, max(0, math.ceil((compiled.cap[p.key] or 0) - get(state.pool, p.key) - EPS)))
              add(state.pending, p.key, whole - keep)
            end
            add(state.pool, p.key, keep)
            add(avail, p.key, keep)           -- usable by later levels this same update
          else
            add(state.pending, p.key, whole)
          end
        end
      end
    end
  end
end

-- Copy of the mutable state, for a dry run that must not change the real one.
local function clone_state(s)
  local c = { progress = {}, frac = {}, pool = {}, pending = {}, blocked = s.blocked, share = s.share }
  for i, v in pairs(s.progress) do c.progress[i] = v end
  for i, t in pairs(s.frac) do
    local n = {}
    for k, v in pairs(t) do n[k] = v end
    c.frac[i] = n
  end
  for k, v in pairs(s.pool) do c.pool[k] = v end
  for k, v in pairs(s.pending) do c.pending[k] = v end
  return c
end

-- Energy the consumers would really use this update at full power: a dry run of their levels on a copy of
-- the state with unlimited energy. Ingredients, back-pressure and unfinished crafts all limit it, so
-- generators never burn fuel for work that cannot happen.
local function dry_work(compiled, state, dt, avail)
  local copy_avail = {}
  for k, v in pairs(avail) do copy_avail[k] = v end
  local ds = clone_state(state)
  local dres = { consumed_external = {}, consumed = {}, produced = {}, crafts = {}, energy = 0, generated = 0 }
  local budget = { left = 1e300 }
  for _, level in ipairs(compiled.levels) do
    run_level(compiled, ds, level, dt, 1, copy_avail, budget, dres)
  end
  return dres.energy
end

--- Machines shared between lines (compiled.groups: lines whose machines are identical). A machine can switch to the line
-- that needs it, so the machines of a line held back by its ingredients or output room are lent to the others of its
-- group: a lender keeps what it really used (plus a margin, at least a tenth of its own), the others split the rest in
-- proportion to their machines. state.share[i] multiplies the rate of step i; it is recomputed after every update from
-- state.limit, which run_level sets. A group never runs more machines than it owns.
function E.rebalance(compiled, state, dt, f, result)
  if f <= 0 then return end
  state.share = state.share or {}
  for _, group in ipairs(compiled.groups) do
    local total, lent, want_n = 0, 0, 0
    local lender = {}
    for _, i in ipairs(group) do
      local st = compiled.steps[i]
      total = total + st.count
      if state.limit and state.limit[i] then
        local nominal = st.rate * dt * f
        local used = nominal > 0 and ((result.crafts[i] or 0) / nominal) or 0
        local m = min(1, max(0.1, used * 1.25))
        lender[i] = m
        lent = lent + m * st.count
      else
        want_n = want_n + st.count
      end
    end
    local boost = want_n > 0 and (total - lent) / want_n or 1
    for _, i in ipairs(group) do state.share[i] = lender[i] or boost end
  end
end

--- Advance a factory by `dt` ticks.
-- snapshot = { inputs = { [key] = count available in the input port }, energy = J in the grid buffer,
--              free = J that free sources (solar, wind) delivered during these ticks }
-- Returns { consumed_external = {key=n}, consumed = {key=n}, produced = {key=n}, energy = J used in total,
--           energy_grid = J of it taken from the grid buffer, generated = J made by generator steps,
--           free_used, reserve_used = J used from free sources and from the reserve,
--           energy_lost = J of free or generated energy that found no use or room,
--           crafts = {[i]=n}, satisfaction = 0..1 }
-- The caller must remove `consumed_external` from the input port and pay `energy_grid`.
-- Energy order (docs/ENERGY_ENGINE.md): free sources, then the reserve (accumulators), then generator steps
-- (they burn only what is still needed), then the grid. With snapshot.export_room (power export on), surplus
-- goes to the grid up to that room first, and generators also run for it. Unused energy refills the reserve;
-- what does not fit is lost. Energy in = energy used + change of reserve + exported + lost, exactly.
function E.update(compiled, state, dt, snapshot)
  local result = { consumed_external = {}, consumed = {}, produced = {}, crafts = {}, energy = 0, energy_grid = 0,
                   generated = 0, free_used = 0, reserve_used = 0, energy_lost = 0, satisfaction = 1 }
  local grid = snapshot.energy or 0
  local drain = (compiled.drain or 0) * dt

  -- Energy the consumers would use at full speed.
  local work = 0
  for _, st in ipairs(compiled.steps) do work = work + st.rate * dt * st.energy_per_craft end

  local avail = {}
  for k, v in pairs(state.pool) do avail[k] = v end
  for k, v in pairs(snapshot.inputs or {}) do add(avail, k, v) end

  local pw = compiled.power
  local internal = 0
  -- Power export: J the grid took from the factory's power output since the last update (0 when not exporting).
  -- Surplus goes to the grid first, then to the accumulators; generators also run for it (only what was taken).
  local out_room = pw and max(0, snapshot.export_room or 0) or 0
  result.exported = 0
  if pw then
    work = dry_work(compiled, state, dt, avail)   -- only what can really run decides how much to generate
    local need = drain + work
    local free = snapshot.free or 0
    local from_free = min(need, free)
    local surplus = free - from_free
    local to_grid = min(surplus, out_room)
    surplus, out_room = surplus - to_grid, out_room - to_grid
    result.exported = to_grid
    local reserve = state.reserve or 0
    local slack = pw.slack or 0
    -- Surplus of free sources charges the reserve, up to its capacity and flow limit.
    local charge = min(surplus, max(0, pw.reserve_cap - reserve), (pw.charge_per_tick or 0) * dt + slack)
    reserve = reserve + charge
    result.energy_lost = result.energy_lost + (surplus - charge)
    need = need - from_free
    local from_reserve = min(need, reserve, (pw.discharge_per_tick or 0) * dt + slack)
    reserve = reserve - from_reserve
    need = need - from_reserve
    -- Accumulators also feed the grid, within their flow limit, like native ones.
    local reserve_out = min(out_room, reserve, max(0, (pw.discharge_per_tick or 0) * dt + slack - from_reserve))
    reserve, out_room = reserve - reserve_out, out_room - reserve_out
    result.exported = result.exported + reserve_out
    state.reserve = reserve
    result.free_used, result.reserve_used = from_free, from_reserve + reserve_out
    local made = 0
    need = need + out_room   -- generators also cover what the grid still takes; the rest is exported below
    if need > EPS and (pw.chain or 0) > 0 then
      -- Generators run at the share of their full power that the remaining need asks for.
      local gf = min(1, need / (pw.chain * dt))
      local gbudget = { left = 0 }
      for _, level in ipairs(pw.levels or {}) do
        run_level(compiled, state, level, dt, gf, avail, gbudget, result, true)
      end
      made = result.generated
    end
    internal = from_free + from_reserve + made
  end

  -- Drain is paid first, like a native idle machine.
  local total = grid + internal
  local paid_drain = min(drain, total)
  result.energy = paid_drain
  local budget = { left = total - paid_drain }

  -- Satisfaction: compare the energy of the work that could be done with what is available.
  local f = 1
  if drain > 0 and paid_drain < drain then f = 0
  elseif work > 0 and budget.left < work then f = budget.left / work end
  result.satisfaction = f

  for _, level in ipairs(compiled.levels) do
    run_level(compiled, state, level, dt, f, avail, budget, result)
  end
  if compiled.groups then E.rebalance(compiled, state, dt, f, result) end

  if pw then
    local used = min(result.energy, internal)
    result.energy_grid = result.energy - used
    local leftover = internal - used
    local to_grid = min(max(0, leftover), out_room)
    leftover, result.exported = leftover - to_grid, result.exported + to_grid
    if leftover > 0 then
      local reserve = state.reserve or 0
      local back = min(leftover, max(0, pw.reserve_cap - reserve))
      state.reserve = reserve + back
      result.energy_lost = result.energy_lost + (leftover - back)
    end
  else
    result.energy_grid = result.energy
  end

  -- Storage only: a plan without machines but with accumulators charges them from the grid, whenever the grid is not
  -- asking for power from the factory (then the reserve feeds it instead), up to the accumulators' flow limit.
  result.stored = 0
  if pw and #compiled.steps == 0 and (pw.reserve_cap or 0) > 0 and (result.exported or 0) <= EPS then
    local reserve = state.reserve or 0
    local take = min(max(0, grid - result.energy_grid), max(0, pw.reserve_cap - reserve), (pw.charge_per_tick or 0) * dt + (pw.slack or 0))
    if take > 0 then
      state.reserve = reserve + take
      result.energy_grid = result.energy_grid + take
      result.stored = take
    end
  end
  return result
end

--- Move pending outputs to the output port. `insert(key, n)` must return how many were accepted.
function E.flush(state, insert)
  local keys = {}
  for k in pairs(state.pending) do keys[#keys + 1] = k end
  table.sort(keys)
  local moved = {}
  for _, k in ipairs(keys) do
    local n = state.pending[k]
    local ok = insert(k, n)
    if ok > 0 then
      add(state.pending, k, -ok)
      moved[k] = ok
    end
  end
  return moved
end

--- Dependency levels from steps (Tarjan SCC + longest path). Steps in one cycle share a level.
function E.levels(steps)
  local producers = {}
  for i, st in ipairs(steps) do
    for _, p in ipairs(st.products) do
      producers[p.key] = producers[p.key] or {}
      table.insert(producers[p.key], i)
    end
  end
  -- edges: producer -> consumer
  local out = {}
  for i = 1, #steps do out[i] = {} end
  for j, st in ipairs(steps) do
    for _, ing in ipairs(st.ingredients) do
      for _, i in ipairs(producers[ing.key] or {}) do
        if i ~= j then out[i][#out[i] + 1] = j end
      end
    end
  end
  for i = 1, #steps do table.sort(out[i]) end

  local index, low, onstack, stack, comp, ncomp, counter = {}, {}, {}, {}, {}, 0, 0
  local function strong(v)
    counter = counter + 1
    index[v], low[v] = counter, counter
    stack[#stack + 1] = v
    onstack[v] = true
    for _, w in ipairs(out[v]) do
      if not index[w] then
        strong(w)
        low[v] = min(low[v], low[w])
      elseif onstack[w] then
        low[v] = min(low[v], index[w])
      end
    end
    if low[v] == index[v] then
      ncomp = ncomp + 1
      repeat
        local w = table.remove(stack)
        onstack[w] = false
        comp[w] = ncomp
      until w == v
    end
  end
  for v = 1, #steps do if not index[v] then strong(v) end end

  -- Longest path over the condensed DAG.
  local depth = {}
  for c = 1, ncomp do depth[c] = 1 end
  local changed = true
  local guard = 0
  while changed do
    changed = false
    guard = guard + 1
    if guard > ncomp + 1 then break end
    for v = 1, #steps do
      for _, w in ipairs(out[v]) do
        local cv, cw = comp[v], comp[w]
        if cv ~= cw and depth[cw] < depth[cv] + 1 then
          depth[cw] = depth[cv] + 1
          changed = true
        end
      end
    end
  end
  local levels, maxd = {}, 0
  for v = 1, #steps do
    local d = depth[comp[v]]
    levels[d] = levels[d] or {}
    table.insert(levels[d], v)
    maxd = max(maxd, d)
  end
  local result = {}
  for d = 1, maxd do if levels[d] then result[#result + 1] = levels[d] end end
  return result
end

return E
