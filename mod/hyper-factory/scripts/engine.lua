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
-- }
--- Mutable state (persisted in `storage`):
-- { progress = { [i] = 0..1 }, frac = { [i] = { [key] = 0..1 } }, pool = { [key] = n }, pending = { [key] = n } }

function E.new_state(compiled)
  local s = { progress = {}, frac = {}, pool = {}, pending = {} }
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
  return max(0, cap - held)
end

-- One level of steps. `avail` holds what can still be consumed (internal pool + external snapshot).
local function run_level(compiled, state, level, dt, f, avail, budget, result)
  local steps = compiled.steps
  local want, crafts = {}, {}

  -- 1. What each step could do this update if nothing else limited it.
  for _, i in ipairs(level) do
    local st = steps[i]
    local w = floor(state.progress[i] + st.rate * dt * f + EPS)
    -- Back-pressure: never start crafts whose results cannot be stored.
    for _, p in ipairs(st.products) do
      if p.max > 0 then w = min(w, floor(room(compiled, state, p.key) / p.max)) end
    end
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
    local full = old + st.rate * dt * f
    local advance
    if n >= want[i] and n == floor(full + EPS) then
      state.progress[i] = max(0, full - n)        -- unconstrained: keep partial work
      advance = st.rate * dt * f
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
            add(state.pool, p.key, whole)
            add(avail, p.key, whole)          -- usable by later levels this same update
          else
            add(state.pending, p.key, whole)
          end
        end
      end
    end
  end
end

--- Advance a factory by `dt` ticks.
-- snapshot = { inputs = { [key] = count available in the input port }, energy = J available }
-- Returns { consumed_external = {key=n}, consumed = {key=n}, produced = {key=n}, energy = J,
--           crafts = {[i]=n}, satisfaction = 0..1 }
-- The caller must remove `consumed_external` from the input port and pay `energy`.
function E.update(compiled, state, dt, snapshot)
  local result = { consumed_external = {}, consumed = {}, produced = {}, crafts = {}, energy = 0, satisfaction = 1 }
  local energy = snapshot.energy or 0

  -- Drain is paid first, like a native idle machine.
  local drain = (compiled.drain or 0) * dt
  local paid_drain = min(drain, energy)
  result.energy = paid_drain
  local budget = { left = energy - paid_drain }

  -- Satisfaction: compare the energy of the work that could be done with what is available.
  local work = 0
  for i, st in ipairs(compiled.steps) do work = work + st.rate * dt * st.energy_per_craft end
  local f = 1
  if drain > 0 and paid_drain < drain then f = 0
  elseif work > 0 and budget.left < work then f = budget.left / work end
  result.satisfaction = f

  local avail = {}
  for k, v in pairs(state.pool) do avail[k] = v end
  for k, v in pairs(snapshot.inputs or {}) do add(avail, k, v) end
  for _, level in ipairs(compiled.levels) do
    run_level(compiled, state, level, dt, f, avail, budget, result)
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
