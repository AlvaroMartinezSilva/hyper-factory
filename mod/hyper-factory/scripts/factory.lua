-- Runtime lifecycle of compressed factories: placement, ports, scheduled simulation, removal and unpacking.
-- All state lives in `storage`, and every decision depends only on game state, so multiplayer stays deterministic.

local engine = require("scripts.engine")
local C = require("scripts.compiler")

local F = {}

local INPUT, OUTPUT = "hyper-factory-input-port", "hyper-factory-output-port"
-- Port offsets from the factory centre (5x5): inputs on west and north edges, outputs on east and south.
local PORTS = {}
for y = -2, 2 do PORTS[#PORTS + 1] = { INPUT, -2, y } end
for x = -1, 1 do PORTS[#PORTS + 1] = { INPUT, x, -2 } end
for y = -2, 2 do PORTS[#PORTS + 1] = { OUTPUT, 2, y } end
for x = -1, 1 do PORTS[#PORTS + 1] = { OUTPUT, x, 2 } end

local function setting(name) return settings.global[name].value end

function F.init_storage()
  storage.factories = storage.factories or {}
  storage.port_owner = storage.port_owner or {}
  storage.buckets = storage.buckets or {}
  storage.next_link_id = storage.next_link_id or 0
end

local function interval() return setting("hyper-factory-update-interval") end

function F.rebuild_buckets()
  F.init_storage()
  storage.buckets = {}
  storage.bucket_size = interval()
  local ids = {}
  for id in pairs(storage.factories) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local slot = id % storage.bucket_size
    storage.buckets[slot] = storage.buckets[slot] or {}
    table.insert(storage.buckets[slot], id)
  end
end

local function bucket_add(id)
  if storage.bucket_size ~= interval() then F.rebuild_buckets() return end
  local slot = id % storage.bucket_size
  storage.buckets[slot] = storage.buckets[slot] or {}
  table.insert(storage.buckets[slot], id)
end

local function bucket_remove(id)
  local slot = id % (storage.bucket_size or 1)
  local b = storage.buckets[slot]
  if not b then return end
  for i = #b, 1, -1 do if b[i] == id then table.remove(b, i) end end
end

local function compile(f)
  if not f.plan then f.compiled = nil; f.status = "unconfigured"; return end
  local compiled, err = C.build(f.plan, interval(), setting("hyper-factory-buffer-intervals"), setting("hyper-factory-energy-surcharge"))
  if not compiled then
    f.compiled = nil
    f.status = "invalid: " .. err
    return
  end
  f.compiled = compiled
  if not f.state or #f.state.progress ~= #compiled.steps then
    local old = f.state
    f.state = engine.new_state(compiled)
    if old then f.state.pool, f.state.pending = old.pool or {}, old.pending or {} end
  end
  f.status = f.status or "starting"
  if f.entity and f.entity.valid then
    f.entity.electric_buffer_size = math.max(1, compiled.max_power * interval() * 2)
  end
end

function F.recompile_all()
  for _, f in pairs(storage.factories) do compile(f) end
  F.rebuild_buckets()
end

local function inventories(f)
  return f.input and f.input.valid and f.input.get_inventory(defines.inventory.chest),
    f.output and f.output.valid and f.output.get_inventory(defines.inventory.chest)
end

--- Register a newly built factory entity. `data` is the item tag table or nil (unconfigured frame).
function F.on_built(entity, data)
  F.init_storage()
  local surface, force, pos = entity.surface, entity.force, entity.position
  storage.next_link_id = storage.next_link_id + 1
  local in_link = storage.next_link_id
  storage.next_link_id = storage.next_link_id + 1
  local out_link = storage.next_link_id
  local f = { entity = entity, ports = {}, totals = { produced = {}, consumed = {} } }
  for _, p in ipairs(PORTS) do
    local port = surface.create_entity({ name = p[1], position = { pos.x + p[2], pos.y + p[3] }, force = force, create_build_effect_smoke = false })
    if port then
      port.link_id = (p[1] == INPUT) and in_link or out_link
      port.destructible = false
      f.ports[#f.ports + 1] = port
      storage.port_owner[port.unit_number] = entity.unit_number
      if p[1] == INPUT and not f.input then f.input = port end
      if p[1] == OUTPUT and not f.output then f.output = port end
    end
  end
  if data and data.plan then
    f.plan = data.plan
    f.state = data.state
    f.totals = data.totals or f.totals
  end
  storage.factories[entity.unit_number] = f
  compile(f)
  -- Items that were inside the original machines go to the input port; overflow waits as pending output.
  if data and data.contents then
    local inv = inventories(f)
    for _, c in ipairs(data.contents) do
      local n = inv and inv.insert({ name = c.name, quality = c.quality, count = c.count }) or 0
      if n < c.count and f.state then
        local k = C.key(c.name, c.quality)
        f.state.pending[k] = (f.state.pending[k] or 0) + (c.count - n)
      end
    end
  end
  f.escrow = data and data.escrow or nil
  bucket_add(entity.unit_number)
  return f
end

local function flow(stats, key, count)
  if count == 0 then return end
  local name, quality = C.split(key)
  pcall(function() stats.on_flow({ name = name, quality = quality }, count) end)
end

--- Simulate one interval for one factory.
function F.update(id, dt)
  local f = storage.factories[id]
  if not f then return end
  local e = f.entity
  if not (e and e.valid) then F.forget(id) return end
  if not f.compiled then return end
  local inv_in, inv_out = inventories(f)
  if not (inv_in and inv_out) then f.status = "ports missing" return end

  local inputs = {}
  for _, c in pairs(inv_in.get_contents()) do
    local k = C.key(c.name, c.quality)
    if f.compiled.inputs[k] then inputs[k] = (inputs[k] or 0) + c.count end
  end
  local r = engine.update(f.compiled, f.state, dt, { inputs = inputs, energy = e.energy })

  for k, n in pairs(r.consumed_external) do
    local name, quality = C.split(k)
    local removed = inv_in.remove({ name = name, quality = quality, count = n })
    if removed ~= n then
      -- The engine only asked for what the snapshot showed in the same tick, so this cannot happen.
      log("Hyper Factory " .. id .. ": removed " .. removed .. " of " .. n .. " " .. k)
      f.status = "error: input mismatch"
    end
  end
  e.energy = math.max(0, e.energy - r.energy)

  engine.flush(f.state, function(k, n)
    local name, quality = C.split(k)
    return inv_out.insert({ name = name, quality = quality, count = n })
  end)

  local stats = e.force.get_item_production_statistics(e.surface)
  for k, n in pairs(r.produced) do flow(stats, k, n); f.totals.produced[k] = (f.totals.produced[k] or 0) + n end
  for k, n in pairs(r.consumed) do flow(stats, k, -n); f.totals.consumed[k] = (f.totals.consumed[k] or 0) + n end

  if r.energy > 0 then
    for pollutant, perj in pairs(f.compiled.pollution_per_joule) do
      local amount = r.energy * perj
      if amount > 0 then pcall(function() e.surface.pollute(e.position, amount, e.name) end) end
    end
  end

  local crafted = next(r.crafts) ~= nil
  if not crafted then
    -- A long recipe (Py breeders run for minutes) is working while its progress grows.
    for _, p in pairs(f.state.progress) do if p > 0 then crafted = true break end end
  end
  if r.satisfaction < 0.999 then f.status = (r.satisfaction <= 0) and "no power" or "low power"
  elseif crafted then f.status = "working"
  elseif next(f.state.pending) then f.status = "output full"
  else f.status = "waiting for input" end
  f.last = { energy = r.energy, dt = dt, satisfaction = r.satisfaction, crafts = r.crafts }
end

function F.on_tick(tick)
  if not storage.factories then F.init_storage() end
  local size = storage.bucket_size
  if not size or size ~= interval() then F.rebuild_buckets(); size = storage.bucket_size end
  local b = storage.buckets[tick % size]
  if not b then return end
  for i = #b, 1, -1 do F.update(b[i], size) end
end

--- Everything a factory owns, as item lists: escrow (machines, modules), virtual buffers and port contents.
local function owned_items(f)
  local items, index = {}, {}
  local function put(name, quality, count)
    if count <= 0 then return end
    local k = C.key(name, quality)
    if index[k] then items[index[k]].count = items[index[k]].count + count
    else items[#items + 1] = { name = name, quality = quality, count = count }; index[k] = #items end
  end
  for _, c in ipairs(f.escrow or {}) do put(c.name, c.quality, c.count) end
  if f.state then
    for k, n in pairs(f.state.pool) do local a, b = C.split(k); put(a, b, n) end
    for k, n in pairs(f.state.pending) do local a, b = C.split(k); put(a, b, n) end
  end
  return items
end

local function port_items(f)
  local items = {}
  local inv_in, inv_out = inventories(f)
  for _, inv in ipairs({ inv_in or false, inv_out or false }) do
    if inv then for _, c in pairs(inv.get_contents()) do items[#items + 1] = { name = c.name, quality = c.quality, count = c.count } end end
  end
  return items
end

local function give(items, target, surface, position, force)
  for _, c in ipairs(items) do
    local left = c.count
    if target then left = left - target.insert({ name = c.name, quality = c.quality, count = left }) end
    while left > 0 do
      local proto = prototypes.item[c.name]
      local n = math.min(left, proto and proto.stack_size or left)
      surface.spill_item_stack({ position = position, stack = { name = c.name, quality = c.quality, count = n }, enable_looted = true, force = force, allow_belts = false })
      left = left - n
    end
  end
end

local function destroy_ports(f)
  for _, p in ipairs(f.ports or {}) do
    if p.valid then
      storage.port_owner[p.unit_number] = nil
      p.destroy()
    end
  end
end

function F.forget(id)
  local f = storage.factories[id]
  if f then destroy_ports(f) end
  storage.factories[id] = nil
  bucket_remove(id)
end

--- Mined by a player or robot: the factory goes back into one item that keeps plan, escrow and state.
-- Port contents are real items and go to the miner's buffer (or the ground).
function F.on_mined(entity, buffer)
  local id = entity.unit_number
  local f = storage.factories[id]
  if not f then return end
  local items = port_items(f)
  local inv_in, inv_out = inventories(f)
  if inv_in then inv_in.clear() end
  if inv_out then inv_out.clear() end
  if buffer then
    for i = 1, #buffer do
      local stack = buffer[i]
      if stack.valid_for_read and stack.name == "hyper-factory" then
        if f.plan then
          stack.tags = { plan = f.plan, state = f.state, escrow = f.escrow, totals = f.totals }
          pcall(function() stack.custom_description = F.describe(f) end)
        end
        break
      end
    end
  end
  give(items, buffer, entity.surface, entity.position, entity.force)
  F.forget(id)
end

--- Unpack: return machines, modules, beacons, buffered items and port contents; leave an empty frame.
function F.unpack(id, player)
  local f = storage.factories[id]
  if not f or not f.entity.valid then return false end
  local e = f.entity
  local surface, position, force = e.surface, e.position, e.force
  local items = owned_items(f)
  for _, c in ipairs(port_items(f)) do items[#items + 1] = c end
  items[#items + 1] = { name = "hyper-factory", quality = "normal", count = 1 }
  local target = player and player.valid and player.get_main_inventory() or nil
  F.forget(id)
  e.destroy({ raise_destroy = true })
  give(items, target, surface, position, force)
  return true
end

function F.describe(f)
  if not f.plan then return "Empty frame" end
  local parts = {}
  for _, s in ipairs(f.plan.steps) do parts[#parts + 1] = s.count .. "x " .. s.recipe end
  return "Packed factory: " .. table.concat(parts, ", ")
end

function F.owner_of(entity)
  if not (entity and entity.valid) or not storage.factories then return nil end
  if entity.name == "hyper-factory" then return entity.unit_number end
  return storage.port_owner[entity.unit_number]
end

return F
