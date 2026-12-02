-- Runtime lifecycle of compressed factories: placement, ports, scheduled simulation, removal and unpacking.
-- All state lives in `storage`, and every decision depends only on game state, so multiplayer stays deterministic.

local engine = require("scripts.engine")
local C = require("scripts.compiler")
local solar = require("scripts.solar")
local P = require("scripts.power")   -- every require must run while control.lua loads, never later
local L = require("scripts.library")
local SIZES = require("scripts.sizes")

local F = {}

-- Building entity name -> size entry (scripts/sizes.lua).
F.BUILDINGS = {}
for _, s in ipairs(SIZES) do F.BUILDINGS[s.name] = s end
function F.is_building(entity) return entity and entity.valid and F.BUILDINGS[entity.name] ~= nil end
local function size_of(f)
  return (f.entity and f.entity.valid and F.BUILDINGS[f.entity.name]) or SIZES[1]
end
F.size_of = size_of

-- Item ports: one input inventory and one output inventory per building, like the original Super Factory. The input
-- covers the whole building except its east column, so inserters and loaders feed it from the west, north and south;
-- the output is the east column. (Before 0.10.1 every edge tile had its own 1x1 port, all sharing one inventory;
-- those prototypes stay so old saves load, and the ports are replaced on load.)
local function IN_PORT(n) return "hyper-factory-in-req-" .. n end
local function OUT_PORT(n) return "hyper-factory-out-" .. n end
local OLD_INPUTS = { ["hyper-factory-input-port"] = true, ["hyper-factory-input-port-south"] = true }
local function is_input(name) return OLD_INPUTS[name] or name:find("^hyper%-factory%-in%-") ~= nil end
local FLUID_IN, FLUID_OUT = "hyper-factory-fluid-input", "hyper-factory-fluid-output"
local D = defines.direction
-- Edge tiles of the 5x5 factory: inputs on the west and north edges, outputs on the east and south edges.
-- Fluid ports take tiles in this order (with the side their pipe opens to); item ports take the rest.
-- (Kept as they were before 0.8 so placed small factories keep their ports.)
local FLUID_IN_TILES = { { -2, 0, D.west }, { 0, -2, D.north }, { -2, -2, D.west }, { -2, 2, D.west }, { -1, -2, D.north }, { 1, -2, D.north } }
local FLUID_OUT_TILES = { { 2, 0, D.east }, { 0, 2, D.south }, { 2, 2, D.east }, { 2, -2, D.east }, { 1, 2, D.south }, { -1, 2, D.south } }
-- Heat port (factories with heat machines): one input edge tile no fluid port uses, (-h, -1) on every size.
local HEAT_IN = "hyper-factory-heat-input"

-- Fluid tiles of a bigger building (n tiles a side): from the middle of the west and north edges outwards, taking
-- turns; outputs mirror them on the east and south edges. Pure function of n.
local tiles_cache = {}
local function fluid_tiles(n)
  if n == 5 then return FLUID_IN_TILES, FLUID_OUT_TILES end
  if tiles_cache[n] then return tiles_cache[n][1], tiles_cache[n][2] end
  local h = (n - 1) / 2
  local west, north = {}, {}
  for k = 0, h do
    for _, y in ipairs(k == 0 and { 0 } or { -k, k }) do
      if y ~= -1 then west[#west + 1] = { -h, y, D.west } end
    end
    if k <= h - 1 then
      for _, x in ipairs(k == 0 and { 0 } or { -k, k }) do north[#north + 1] = { x, -h, D.north } end
    end
  end
  local fin, fout = {}, {}
  for i = 1, math.max(#west, #north) do
    if west[i] then fin[#fin + 1] = west[i] end
    if north[i] then fin[#fin + 1] = north[i] end
  end
  for i, t in ipairs(fin) do fout[i] = { -t[1], -t[2], t[3] == D.west and D.east or D.south } end
  tiles_cache[n] = { fin, fout }
  return fin, fout
end

local function layout(compiled, n)
  n = n or 5
  local h = (n - 1) / 2
  local in_tiles, out_tiles = fluid_tiles(n)
  local fin = compiled and compiled.fluids_in or {}
  local fout = compiled and compiled.fluids_out or {}
  local taken, ports = {}, {}
  if compiled and compiled.heat_min then
    ports[#ports + 1] = { HEAT_IN, -h, -1, D.north }
    taken[-h .. "," .. -1] = true
  end
  for i, k in ipairs(fin) do
    local tile = in_tiles[i]
    ports[#ports + 1] = { FLUID_IN, tile[1], tile[2], tile[3], k }
    taken[tile[1] .. "," .. tile[2]] = true
  end
  for i, k in ipairs(fout) do
    local tile = out_tiles[i]
    ports[#ports + 1] = { FLUID_OUT, tile[1], tile[2], tile[3], k }
    taken[tile[1] .. "," .. tile[2]] = true
  end
  -- The two item inventories overlap the fluid and heat ports, which have no item slots, so inserters still find them.
  ports[#ports + 1] = { IN_PORT(n), -0.5, 0 }
  ports[#ports + 1] = { OUT_PORT(n), h, 0 }
  return ports
end

-- Fluid access through the port's fluid segment (the whole connected pipe network), or its own box.
local function fluid_read(port)
  if port.has_fluid_segment(1) then return port.get_fluid_segment_fluid(1) end
  return port.get_fluid(1)
end
local function fluid_remove(port, amount)
  local r
  if port.has_fluid_segment(1) then r = port.remove_fluid_segment_fluid(1, amount) else r = port.remove_fluid(1, amount) end
  return r and r.amount or 0
end
local function fluid_add(port, fluid)
  if port.has_fluid_segment(1) then return port.add_fluid_segment_fluid(1, fluid) end
  return port.add_fluid(1, fluid)
end
local function fluid_layout_key(compiled)
  return table.concat(compiled.fluids_in, ",") .. ">" .. table.concat(compiled.fluids_out, ",") .. (compiled.heat_min and "|heat" or "")
end

-- Joules per degree of the heat port, from its prototype.
local function heat_capacity()
  local p = prototypes.entity[HEAT_IN]
  local hb = p and p.heat_buffer_prototype
  return hb and hb.specific_heat or 1e7
end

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
  local force = f.entity and f.entity.valid and f.entity.force or nil
  -- The output multiplier runs n copies of the plan's machines; it is never less than one copy here,
  -- so ports and buffers exist while the factory waits for its first machines.
  local plan = C.scale_plan(f.plan, math.max(1, f.multiplier or 1))
  if f.frac then plan = C.scale_partial(plan, f.frac) end
  local compiled, err = C.build(plan, interval(), setting("hyper-factory-buffer-intervals"), setting("hyper-factory-energy-surcharge"), force)
  if not compiled then
    f.compiled = nil
    f.status = "invalid: " .. err
    return
  end
  local fits, why = L.fits(compiled, size_of(f))
  if not fits then
    f.compiled = nil
    f.status = "invalid: " .. why
    return
  end
  if f.fluid_layout and f.fluid_layout ~= fluid_layout_key(compiled) then
    f.compiled = nil
    f.status = "invalid: fluids changed after a mod update; unpack and compress again"
    return
  end
  f.compiled = compiled
  if f.state then f.state.share, f.state.limit = nil, nil end   -- machine shares follow the plan that was compiled
  if not f.state or #f.state.progress ~= #compiled.steps then
    local old = f.state
    f.state = engine.new_state(compiled)
    if old then f.state.pool, f.state.pending, f.state.reserve = old.pool or {}, old.pending or {}, old.reserve or 0 end
  end
  f.status = f.status or "starting"
  if f.entity and f.entity.valid then
    -- A plan of accumulators only also needs room for what it charges them with from the grid.
    local charge = (#compiled.steps == 0 and compiled.power and compiled.power.charge_per_tick or 0) * interval()
    f.entity.electric_buffer_size = math.max(1, compiled.max_power * interval() * 2 + 2 * charge)
  end
end

function F.recompile_all()
  for _, f in pairs(storage.factories) do compile(f) end
  F.rebuild_buckets()
end

-- Research changes recipe and mining productivity and unlocks qualities; Pyanodons TURD choices change machine
-- effects, recipes and machines. Plans are rebuilt for the force as it is now (C.effective); the running state,
-- buffers and inventories stay.
function F.recompile_force(force)
  for _, f in pairs(storage.factories or {}) do
    if f.entity and f.entity.valid and f.entity.force == force and f.plan then compile(f) end
  end
end

local function inventories(f)
  return f.input and f.input.valid and f.input.get_inventory(defines.inventory.chest),
    f.output and f.output.valid and f.output.get_inventory(defines.inventory.chest)
end

-- Create one port of the layout and record it on the factory. Returns the port or nil.
local function make_port(f, p)
  local entity = f.entity
  local port = entity.surface.create_entity({ name = p[1], position = { entity.position.x + p[2], entity.position.y + p[3] },
    direction = p[4], force = entity.force, create_build_effect_smoke = false })
  if not port then return nil end
  port.destructible = false
  f.ports[#f.ports + 1] = port
  storage.port_owner[port.unit_number] = entity.unit_number
  if p[5] then
    local fname = C.split(p[5])
    pcall(port.set_fluid_filter, 1, fname)
    rendering.draw_sprite({ sprite = "fluid/" .. fname, target = port, surface = entity.surface, x_scale = 0.4, y_scale = 0.4 })
    if p[1] == FLUID_IN then f.fluid_in[p[5]] = port else f.fluid_out[p[5]] = port end
  elseif p[1] == HEAT_IN then
    f.heat = port
  else
    if port.type == "linked-container" then port.link_id = is_input(p[1]) and f.in_link or f.out_link end
    if is_input(p[1]) and not f.input then f.input = port end
    if not is_input(p[1]) and not f.output then f.output = port end
  end
  return port
end

-- Change the ports of a running factory to the layout its (changed) plan needs. New ports are made first and
-- the unwanted ones removed afterwards, so the linked item inventory never loses its last port.
local function relayout(f)
  if f.plan and not f.compiled then return end   -- an invalid plan keeps the ports it has
  f.in_link = f.in_link or (f.input and f.input.valid and f.input.link_id)
  f.out_link = f.out_link or (f.output and f.output.valid and f.output.link_id)
  local pos = f.entity.position
  local function sig(name, x, y, key) return name .. "|" .. x .. "|" .. y .. "|" .. (key or "") end
  local have = {}
  for _, port in ipairs(f.ports) do
    if port.valid then
      local key
      for k, pr in pairs(f.fluid_in) do if pr == port then key = k end end
      for k, pr in pairs(f.fluid_out) do if pr == port then key = k end end
      have[sig(port.name, port.position.x - pos.x, port.position.y - pos.y, key)] = port
    end
  end
  f.request_key = nil   -- the input may be a new entity: ask again
  local want, wanted = layout(f.compiled, size_of(f).size), {}
  for _, p in ipairs(want) do wanted[sig(p[1], p[2], p[3], p[5])] = p end
  -- Mapping tables are rebuilt from the ports that stay.
  local keep = {}
  for s, port in pairs(have) do if wanted[s] then keep[s] = port end end
  local fin, fout, heat, input, output = {}, {}, nil, nil, nil
  local ports = {}
  for s, port in pairs(keep) do
    local p = wanted[s]
    ports[#ports + 1] = port
    if p[5] then
      if p[1] == FLUID_IN then fin[p[5]] = port else fout[p[5]] = port end
    elseif p[1] == HEAT_IN then heat = port
    elseif is_input(p[1]) then input = input or port
    else output = output or port end
  end
  local old_ports = f.ports
  f.ports, f.fluid_in, f.fluid_out, f.heat, f.input, f.output = ports, fin, fout, heat, input, output
  for _, p in ipairs(want) do
    if not keep[sig(p[1], p[2], p[3], p[5])] then make_port(f, p) end
  end
  for s, port in pairs(have) do
    if not keep[s] then
      -- An old linked input (before the input became a requester chest) hands its items to the new one.
      if port.type == "linked-container" and is_input(port.name) and f.input and f.input.valid and f.input.type == "logistic-container" then
        local old, new = port.get_inventory(defines.inventory.chest), f.input.get_inventory(defines.inventory.chest)
        if old and new then
          for i = 1, #old do
            local st = old[i]
            if st.valid_for_read then
              local n = new.insert(st)
              if n > 0 then st.count = st.count - n end
              if st.valid_for_read and st.count > 0 and f.entity and f.entity.valid then
                f.entity.surface.spill_item_stack({ position = f.entity.position, stack = st, enable_looted = true, force = f.entity.force, allow_belts = false })
                st.clear()
              end
            end
          end
        end
      end
      storage.port_owner[port.unit_number] = nil
      port.destroy()
    end
  end
  f.fluid_layout = f.compiled and fluid_layout_key(f.compiled) or nil
end

--- After a mod update: give every factory the ports the current version lays out (the item inventories keep their
-- contents through the link id).
function F.relayout_all()
  for _, f in pairs(storage.factories or {}) do
    if f.entity and f.entity.valid then relayout(f) end
  end
end

--- Register a newly built factory entity. `data` is the item tag table or nil (unconfigured frame).
function F.on_built(entity, data)
  F.init_storage()
  local surface, force, pos = entity.surface, entity.force, entity.position
  storage.next_link_id = storage.next_link_id + 1
  local in_link = storage.next_link_id
  storage.next_link_id = storage.next_link_id + 1
  local out_link = storage.next_link_id
  local f = { entity = entity, ports = {}, fluid_in = {}, fluid_out = {}, totals = { produced = {}, consumed = {} } }
  if data and data.plan then
    f.plan = data.plan
    f.state = data.state
    f.totals = data.totals or f.totals
  end
  storage.factories[entity.unit_number] = f
  compile(f)
  -- The plan decides the port layout: one fluid port per fluid, item ports on the remaining edge tiles.
  if f.compiled then f.fluid_layout = fluid_layout_key(f.compiled) end
  f.in_link, f.out_link = in_link, out_link
  for _, p in ipairs(layout(f.compiled, size_of(f).size)) do make_port(f, p) end
  -- A plan from a blueprint (or a packed factory from an older save) is kept in the library, so it can be found
  -- and bound again.
  if f.plan then f.plan_ref = F.library_ref(f, data.plan_name, data.plan_ref) end
  -- Items that were inside the original machines go to the input port; overflow waits as pending output.
  if data and data.contents then
    local inv = inventories(f)
    for _, c in ipairs(data.contents) do
      local n = inv and inv.insert({ name = c.name, quality = c.quality, count = c.count, spoil_percent = c.spoil_percent }) or 0
      if n < c.count and f.state then
        local k = C.key(c.name, c.quality)
        f.state.pending[k] = (f.state.pending[k] or 0) + (c.count - n)
      end
    end
  end
  f.escrow = data and data.escrow or {}
  f.target = data and data.target or 1
  -- Built from a blueprint (or mined before all machines arrived): it runs at the multiplier its machines
  -- in escrow pay for, which may be 0 until they are delivered to the input port.
  if data and data.plan then f.multiplier = data.multiplier or ((data.needs and #data.needs > 0) and 0 or 1) end
  if data and data.paused then f.paused = true end
  if data then f.final, f.buffer = data.final, data.buffer end
  if f.plan then
    local inv_in, inv_out = inventories(f)
    F.sync_equipment(f, inv_in, inv_out)
  end
  bucket_add(entity.unit_number)
  return f
end

local function flow(stats, fstats, key, count)
  if count == 0 then return end
  local name, quality = C.split(key)
  if key == C.HEAT then return end
  if quality == "fluid" then pcall(function() fstats.on_flow(name, count) end)
  else pcall(function() stats.on_flow({ name = name, quality = quality }, count) end) end
end

--- Machines, modules and beacons for one copy of the plan, by item key.
local function per_copy(f)
  local per = {}
  for _, c in ipairs(f.plan and f.plan.escrow or {}) do
    local k = C.key(c.name, c.quality)
    per[k] = (per[k] or 0) + c.count
  end
  return per
end

local function escrow_counts(f)
  local have = {}
  for _, c in ipairs(f.escrow or {}) do
    local k = C.key(c.name, c.quality)
    have[k] = (have[k] or 0) + c.count
  end
  return have
end

--- The input is a requester chest with fixed slots: each item the building needs (missing equipment, and what its
-- machines consume: ingredients, fuel) owns filtered slots, and one logistic request section asks the network for all
-- of them, so construction and logistic robots keep it filled. Equipment is asked for only while it is missing; the
-- inputs are kept at two stacks each. Reapplied only when the list changes. Without room for every item in two
-- stacks each, it asks for one stack each and leaves the slots unfiltered and open.
local function request_equipment(f, inv_in, need)
  local input = f.input
  local old = f.request_proxy
  if old and old.valid then old.destroy() end
  f.request_proxy = nil
  if not (inv_in and input and input.valid and input.type == "logistic-container") then return end
  local wanted, seen = {}, {}
  table.sort(need, function(a, b) return C.key(a.name, a.quality) < C.key(b.name, b.quality) end)
  for _, c in ipairs(need) do
    local k = C.key(c.name, c.quality)
    seen[k] = true
    wanted[#wanted + 1] = { name = c.name, quality = c.quality, count = c.count, equipment = true }
  end
  local keys = {}
  for k in pairs(f.compiled and f.compiled.inputs or {}) do
    if k ~= C.HEAT and not C.is_fluid(k) and not seen[k] then keys[#keys + 1] = k end
  end
  table.sort(keys)
  local size = #inv_in
  local function slots_for(count, stack) return math.max(1, math.ceil(count / stack)) end
  for _, k in ipairs(keys) do
    local name, quality = C.split(k)
    local proto = prototypes.item[name]
    if proto then wanted[#wanted + 1] = { name = name, quality = quality, count = 2 * proto.stack_size } end
  end
  local total = 0
  for _, w in ipairs(wanted) do
    w.stack = prototypes.item[w.name] and prototypes.item[w.name].stack_size or 1
    w.slots = slots_for(w.count, w.stack)
    total = total + w.slots
  end
  local filtered = total <= size
  if filtered then
    -- Spare slots go to the ingredients (room for belts and inserters to buffer more than the request), up to twenty
    -- stacks each; a few slots stay unfiltered for equipment that needs no request.
    local inputs_n = 0
    for _, w in ipairs(wanted) do if not w.equipment then inputs_n = inputs_n + 1 end end
    local spare = size - 5 - total
    if inputs_n > 0 and spare > 0 then
      local extra = math.floor(spare / inputs_n)
      for _, w in ipairs(wanted) do
        if not w.equipment then w.slots = math.min(20, w.slots + extra) end
      end
    end
  end
  if not filtered then
    -- Too many items: one stack each for as many as fit, no filters.
    local kept, used = {}, 0
    for _, w in ipairs(wanted) do
      if used < size then
        w.count, w.slots = math.min(w.count, w.stack), 1
        kept[#kept + 1] = w
        used = used + 1
      end
    end
    wanted = kept
  end
  local sig = (filtered and "f" or "u") .. "|" .. size
  for _, w in ipairs(wanted) do sig = sig .. "|" .. C.key(w.name, w.quality) .. "=" .. w.count end
  if f.request_key == sig then return end
  -- Fixed slots: item i owns the next `slots` slots; a slot holding something else keeps what it has.
  for i = 1, size do pcall(inv_in.set_filter, i, nil) end
  if filtered then
    local slot = 1
    for _, w in ipairs(wanted) do
      for _ = 1, w.slots do
        pcall(inv_in.set_filter, slot, { name = w.name, quality = w.quality, comparator = "=" })
        slot = slot + 1
      end
    end
  end
  -- Slots after the fixed ones (and a few spare for equipment that needs no request) are closed with the bar.
  local fixed = 0
  for _, w in ipairs(wanted) do fixed = fixed + w.slots end
  pcall(inv_in.set_bar, filtered and math.min(size + 1, fixed + 5) or nil)
  local filters = {}
  for _, w in ipairs(wanted) do
    filters[#filters + 1] = { value = { name = w.name, quality = w.quality, comparator = "=" }, min = w.count }
  end
  local ok = pcall(function()
    local sections = input.get_logistic_sections()
    local section = sections.get_section(1) or sections.add_section()
    section.filters = filters
  end)
  f.request_key = ok and sig or nil
end

-- Partial operation: a factory short of machines still runs, every line at the share of its machines it has (at least
-- one of each kind is needed). Returns { steps = {[i] = share}, power = {[i] = share} } or nil when some line has none.
local function partial_shares(f, per, have, target)
  local function avail(k)
    local want = (per[k] or 0) * target
    if want <= 0 then return 1 end
    return math.min(1, (have[k] or 0) / want)
  end
  local function item_of(name)
    local proto = prototypes.entity[name]
    local it = proto and proto.items_to_place_this and proto.items_to_place_this[1]
    return it and it.name
  end
  local function machine_share(name, quality)
    local item = item_of(name)
    if not item then return 1 end
    local share
    for k in pairs(per) do
      local n, q = C.split(k)
      if n == item and (not quality or q == quality) then share = math.min(share or 1, avail(k)) end
    end
    return share or 1
  end
  local out = { steps = {}, power = {} }
  for i, st in ipairs(f.plan.steps) do
    local share = 1
    for name in pairs(st.machines or { [st.machine or (st.spec and st.spec.machine) or "?"] = 1 }) do
      share = math.min(share, machine_share(name, st.spec and st.spec.quality))
    end
    for k in pairs(st.modules or {}) do share = math.min(share, avail(k)) end
    for _, b in ipairs(st.beacon_items or {}) do share = math.min(share, avail(C.key(b.name, b.quality))) end
    if share <= 0 then return nil end
    out.steps[i] = share
  end
  for i, pw in ipairs(f.plan.power or {}) do
    local item = P.place_item(pw.name)
    local share = 1
    for k in pairs(per) do
      local n, q = C.split(k)
      if n == item and q == (pw.quality or "normal") then share = avail(k) end
    end
    if share <= 0 then return nil end
    out.power[i] = share
  end
  return out
end

local function shares_key(sh)
  if not sh then return "" end
  local parts = {}
  for i, v in ipairs(sh.steps) do parts[#parts + 1] = string.format("%.5f", v) end
  for i, v in ipairs(sh.power) do parts[#parts + 1] = "p" .. string.format("%.5f", v) end
  return table.concat(parts, ",")
end

--- Move equipment between the ports and escrow so the factory owns `target` copies of its machines:
--- missing ones are taken from the input port, surplus ones go to the output port (or the ground). The
--- factory then runs at the largest multiplier its escrow pays for. Returns the missing items as text.
function F.sync_equipment(f, inv_in, inv_out)
  if not f.plan then return nil end
  local target = f.target or 1
  local per, have = per_copy(f), escrow_counts(f)
  local missing, surplus, need = {}, {}, {}
  for k, n in pairs(per) do
    local want = n * target
    local h = have[k] or 0
    local name, quality = C.split(k)
    if h < want and inv_in then
      h = h + inv_in.remove({ name = name, quality = quality, count = want - h })
    elseif h > want then
      surplus[#surplus + 1] = { name = name, quality = quality, count = h - want }
      h = want
    end
    have[k] = h
    if h < want then
      missing[#missing + 1] = (want - h) .. "x [item=" .. name .. "]"
      need[#need + 1] = { name = name, quality = quality, count = want - h }
    end
  end
  request_equipment(f, inv_in, need)
  -- Items in escrow that no copy of the plan uses (older saves) stay as they are.
  for k in pairs(have) do if not per[k] then have[k] = nil end end
  local escrow = {}
  for _, c in ipairs(f.escrow or {}) do
    local k = C.key(c.name, c.quality)
    if not per[k] then escrow[#escrow + 1] = c end
  end
  for k, h in pairs(have) do
    if h > 0 then local name, quality = C.split(k); escrow[#escrow + 1] = { name = name, quality = quality, count = h } end
  end
  f.escrow = escrow
  if #surplus > 0 and f.entity and f.entity.valid then
    -- Surplus machines go to the output port; what does not fit is spilled next to the factory.
    for _, c in ipairs(surplus) do
      local left = c.count - (inv_out and inv_out.insert({ name = c.name, quality = c.quality, count = c.count }) or 0)
      if left > 0 then
        f.entity.surface.spill_item_stack({ position = f.entity.position, stack = { name = c.name, quality = c.quality, count = left },
          enable_looted = true, force = f.entity.force, allow_belts = false })
      end
    end
  end
  local active = target
  for k, n in pairs(per) do active = math.min(active, math.floor((have[k] or 0) / n)) end
  local frac
  if active < 1 and #missing > 0 then
    frac = partial_shares(f, per, have, target)
    if frac then active = target end
  end
  local fkey = shares_key(frac)
  if active ~= (f.multiplier or 1) or fkey ~= (f.frac_key or "") then
    f.multiplier = active
    f.frac, f.frac_key = frac, fkey
    if active >= 1 then
      compile(f)
      if not f.compiled and frac then
        -- The reduced plan cannot be built (for example turbines without their boilers): wait for the machines instead.
        f.frac, f.frac_key, f.multiplier = nil, "", 0
      end
    end
  end
  f.needs = nil
  f.missing = #missing > 0 and missing or nil
  if #missing > 0 then
    table.sort(missing)
    local lead = "needs machines in the input port: "
    if active >= 1 and f.frac then
      local low = 1
      for _, v in ipairs(f.frac.steps) do low = math.min(low, v) end
      lead = string.format("running with the machines it has (slowest line at %d%%); needs ", math.floor(low * 100 + 0.5))
    elseif active >= 1 then
      lead = "running at x" .. active .. " of x" .. target .. "; needs "
    end
    f.status = (lead)
      .. table.concat(missing, " ")
    return missing
  end
  return nil
end

--- Set how many copies of its machines a factory should run. Returns true, or false and a reason.
function F.set_target(id, n)
  local f = storage.factories[id]
  if not (f and f.plan) then return false, "no plan" end
  n = math.floor(tonumber(n) or 0)
  if n < 1 or n > 1000 then return false, "the multiplier must be between 1 and 1000" end
  f.target = n
  local inv_in, inv_out = inventories(f)
  F.sync_equipment(f, inv_in, inv_out)
  return true
end

--- The library entry of a factory's plan ({ id, n }), adding the plan to its force's library when it is not there.
function F.library_ref(f, name, ref)
  local force = f.entity.force
  local id, n = L.find(force, f.plan, ref or f.plan_ref)
  if id then return { id = id, n = n } end
  return { id = L.add(force, name or L.default_name(f.plan, force), f.plan, "blueprint"), n = 1 }
end

-- Put items in a player's inventory (when given), else the output port, else on the ground next to the factory.
local function hand_out(f, items, inv_out, player)
  local main = player and player.valid and player.get_main_inventory() or nil
  for _, c in ipairs(items) do
    local left = c.count
    if left > 0 and main then left = left - main.insert({ name = c.name, quality = c.quality, count = left }) end
    if left > 0 and inv_out then left = left - inv_out.insert({ name = c.name, quality = c.quality, count = left }) end
    if left > 0 and f.entity and f.entity.valid then
      f.entity.surface.spill_item_stack({ position = f.entity.position, stack = { name = c.name, quality = c.quality, count = left },
        enable_looted = true, force = f.entity.force, allow_belts = false })
    end
  end
end

-- Whole items the factory buffers inside (pool and pending output). Fluids and heat are not items and are lost,
-- like fluid left in a mined machine.
local function buffered_items(f)
  local items = {}
  if f.state then
    for _, t in ipairs({ f.state.pool or {}, f.state.pending or {} }) do
      for k, n in pairs(t) do
        local whole = math.floor(n + 1e-9)
        if k ~= C.HEAT and not C.is_fluid(k) and whole > 0 then
          local name, quality = C.split(k)
          items[#items + 1] = { name = name, quality = quality, count = whole }
        end
      end
    end
  end
  return items
end

--- Bind a plan to a building. On a building that already runs a plan, buffered items go to the output port, and the
-- machines the new plan does not use too; the ones it uses stay in escrow. `ref` is the plan's library entry
-- ({ id, n }) or nil. Returns true, or false and a reason.
function F.bind(id, plan, ref, player)
  local f = storage.factories[id]
  if not (f and f.entity and f.entity.valid) then return false, "no factory" end
  if not plan or L.empty(plan) then return false, "the plan has no lines" end
  local compiled, err = C.build(plan, 60, 4, 0, f.entity.force)
  if not compiled then return false, err end
  local fits, why = L.fits(compiled, size_of(f))
  if not fits then return false, why end
  local inv_in, inv_out = inventories(f)
  local old = f.escrow or {}
  if f.plan then hand_out(f, buffered_items(f), inv_out, nil) end
  f.plan = C.copy(plan)
  f.plan.contents = {}
  f.plan_ref = ref
  f.state, f.credit, f.fluid_stash, f.last, f.missing, f.paused = nil, nil, nil, nil, nil, nil
  f.final, f.buffer = nil, nil
  f.totals = { produced = {}, consumed = {} }
  f.target = f.target or 1
  f.multiplier = 0
  f.status = "starting"
  f.fluid_layout = nil
  compile(f)
  if not f.compiled then return false, f.status end
  relayout(f)
  inv_in, inv_out = inventories(f)
  local per, keep, back = per_copy(f), {}, {}
  for _, c in ipairs(old) do
    if per[C.key(c.name, c.quality)] then keep[#keep + 1] = c else back[#back + 1] = c end
  end
  f.escrow = keep
  hand_out(f, back, inv_out, player)
  F.take_equipment(id, player)
  F.sync_equipment(f, inv_in, inv_out)
  return true
end

--- Unbind: the building becomes empty. Its machines, modules and buffered items go to the player (when given), else
-- the output port, else the ground. Buffered fluids are lost. Returns true, or false and a reason.
function F.unbind(id, player)
  local f = storage.factories[id]
  if not (f and f.plan) then return false, "no plan" end
  local _, inv_out = inventories(f)
  local items = buffered_items(f)
  for _, c in ipairs(f.escrow or {}) do items[#items + 1] = c end
  f.escrow = {}
  request_equipment(f, nil, {})
  F.exporter(f, false)
  f.plan, f.plan_ref, f.compiled, f.state, f.credit, f.fluid_stash, f.last, f.missing = nil, nil, nil, nil, nil, nil, nil, nil
  f.multiplier, f.target, f.paused = nil, nil, nil
  f.final, f.buffer = nil, nil
  f.totals = { produced = {}, consumed = {} }
  f.status = "unconfigured"
  f.fluid_layout = nil
  relayout(f)
  _, inv_out = inventories(f)
  hand_out(f, items, inv_out, player)
  return true
end

--- Move what a player carries of the machines, modules and beacons the factory still lacks into its input port.
-- Returns the number of items moved.
function F.take_equipment(id, player)
  local f = storage.factories[id]
  if not (f and f.plan and player and player.valid) then return 0 end
  local main = player.get_main_inventory()
  local inv_in = inventories(f)
  if not (main and inv_in) then return 0 end
  local per, have = per_copy(f), escrow_counts(f)
  local moved = 0
  for k, n in pairs(per) do
    local name, quality = C.split(k)
    local want = n * (f.target or 1) - (have[k] or 0) - inv_in.get_item_count({ name = name, quality = quality })
    local take = math.min(want, main.get_item_count({ name = name, quality = quality }))
    if take > 0 then
      local removed = main.remove({ name = name, quality = quality, count = take })
      local put = inv_in.insert({ name = name, quality = quality, count = removed })
      if put < removed then main.insert({ name = name, quality = quality, count = removed - put }) end
      moved = moved + put
    end
  end
  -- The items the machines consume (ingredients, and fuel such as the coal a burner loop needs to start): up to five
  -- stacks of each into the input port, so a factory with nothing in its input can be fed from the inventory.
  for k in pairs(f.compiled and f.compiled.inputs or {}) do
    if k ~= C.HEAT and not C.is_fluid(k) then
      local name, quality = C.split(k)
      local proto = prototypes.item[name]
      local want = 2 * (proto and proto.stack_size or 50) - inv_in.get_item_count({ name = name, quality = quality })
      local take = math.min(want, main.get_item_count({ name = name, quality = quality }))
      if take > 0 then
        local removed = main.remove({ name = name, quality = quality, count = take })
        local put = inv_in.insert({ name = name, quality = quality, count = removed })
        if put < removed then main.insert({ name = name, quality = quality, count = removed - put }) end
        moved = moved + put
      end
    end
  end
  F.sync_equipment(f, inventories(f))
  return moved
end

--- Joules the factory's free sources (solar panels, wind turbines) delivered during the last `dt` ticks on its
-- surface: nominal output times the surface property (percent / 100) times the mean light of the interval.
-- A property that cannot be read counts as 0, never as full output.
local function free_energy(surface, power, dt)
  local light = 1
  if not surface.always_day then
    local t0 = surface.daytime
    if surface.freeze_daytime then light = solar.light(t0, surface.daytime_parameters)
    else light = solar.average(t0 - dt / surface.ticks_per_day, dt / surface.ticks_per_day, surface.daytime_parameters) end
  end
  local total = 0
  for _, fr in ipairs(power.free) do
    local ok, value = pcall(surface.get_property, fr.property or "solar-power")
    if fr.constant then
      total = total + fr.per_tick * dt
    elseif ok and type(value) == "number" and value > 0 then
      total = total + fr.per_tick * dt * solar.factor(value / (fr.default or 100), light, fr.at_day, fr.at_night)
    end
  end
  return total
end

--- The factory's power output entity when it exports (made on demand), or nil (and removed) when it does not.
function F.exporter(f, want)
  local x = f.exporter
  if want and f.entity and f.entity.valid then
    if not (x and x.valid) then
      x = f.entity.surface.create_entity({ name = f.entity.name .. "-power-output", position = f.entity.position, force = f.entity.force })
      if x then x.destructible = false end
      f.exporter = x
    end
    return x
  end
  if x and x.valid then x.destroy() end
  f.exporter = nil
  return nil
end

--- Whether the factory hands its surplus power to the grid. A power-only plan (no machine lines) exports unless the
-- player switched it off; others only when switched on.
function F.exporting(f)
  if f.export ~= nil then return f.export end
  return f.plan ~= nil and #f.plan.steps == 0
end

--- Export the surplus of the factory's own power equipment to the grid (on), or keep it inside (off).
function F.set_export(id, on)
  local f = storage.factories[id]
  if not f then return false, "no factory" end
  f.export = on and true or false
  if not on then F.exporter(f, false) end
  return true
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
  -- Factories placed with 0.1.0 have no fluid port tables.
  f.fluid_in = f.fluid_in or {}
  f.fluid_out = f.fluid_out or {}
  F.sync_equipment(f, inv_in, inv_out)
  F.auto_renewables(f, inv_in)
  if not f.compiled then return end
  if (f.multiplier or 1) < 1 then return end
  if f.paused then f.status = "paused" return end

  -- Fuel is consumed in fractions of an item: whole items leave the port and the unburnt rest is a credit.
  f.credit = f.credit or {}
  local inputs = {}
  for _, c in pairs(inv_in.get_contents()) do
    local k = C.key(c.name, c.quality)
    if f.compiled.inputs[k] then inputs[k] = (inputs[k] or 0) + c.count end
  end
  for k, v in pairs(f.credit) do if f.compiled.inputs[k] then inputs[k] = (inputs[k] or 0) + v end end
  -- Fluid inputs are pulled from the port pipes into a bounded stash. A pipe segment holds about a thousand
  -- units, while one Py craft can burn more fuel fluid than that, so reading the pipe alone could stall forever.
  -- The stash holds two crafts' worth plus two updates of full-speed demand; it is lost on unpack, like fluid
  -- left in a mined machine.
  f.fluid_stash = f.fluid_stash or {}
  local fcap = {}
  for _, st in ipairs(f.compiled.steps) do
    for _, ing in ipairs(st.ingredients) do
      if f.fluid_in[ing.key] then
        local c = fcap[ing.key] or { craft = 0, tick = 0 }
        c.craft = math.max(c.craft, ing.amount)
        c.tick = c.tick + st.rate * ing.amount
        fcap[ing.key] = c
      end
    end
  end
  for k in pairs(f.fluid_stash) do if not f.fluid_in[k] then f.fluid_stash[k] = nil end end
  local warning
  for k, port in pairs(f.fluid_in) do
    if not port.valid then f.status = "ports missing" return end
    local fl = fluid_read(port)
    local name = C.split(k)
    local have = f.fluid_stash[k] or 0
    if fl and fl.name == name and fl.amount > 0 then
      local rg = f.compiled.fluid_ranges[k]
      if rg and (fl.temperature < rg.min - 1e-6 or fl.temperature > rg.max + 1e-6) then
        warning = string.format("%s at %.0f degrees, needs %s to %s", name, fl.temperature, tostring(rg.min), tostring(rg.max))
      else
        local c = fcap[k] or { craft = 0, tick = 0 }
        local room = 2 * c.craft + 2 * c.tick * dt - have
        if room > 1e-9 then have = have + fluid_remove(port, math.min(room, fl.amount)) end
      end
    end
    if have > 1e-9 then f.fluid_stash[k] = have; inputs[k] = have else f.fluid_stash[k] = nil end
  end
  -- Heat: the joules the port holds above the hottest minimum working temperature of its machines.
  local hmin = f.compiled.heat_min
  if hmin then
    if not (f.heat and f.heat.valid) then f.status = "ports missing" return end
    local usable = ((f.heat.temperature or 0) - hmin) * heat_capacity()
    if usable > 0 then inputs[C.HEAT] = usable
    else warning = string.format("heat port at %.0f degrees, needs above %.0f", f.heat.temperature or 0, hmin) end
  end
  local pw = f.compiled.power
  local free = (pw and #pw.free > 0) and free_energy(e.surface, pw, dt) or 0
  -- Power export: the output holds at most one update of the factory's full power; the grid empties it, and the
  -- room left is what the factory hands it next (generators burn only for what was taken).
  local out = F.exporter(f, F.exporting(f) and pw ~= nil)
  local out_cap = out and ((pw.export_per_tick or 0) * dt + free) or 0
  local room = out and math.max(0, out_cap - out.energy) or 0
  local before = {}
  for i, p in pairs(f.state.progress) do before[i] = p end
  F.apply_buffers(f, inv_out)
  -- Labs work only while the force researches something that costs exactly what they make units of.
  local tech = e.force.current_research
  local labs, lab_idle = false, true
  f.state.blocked = nil
  for i, st in ipairs(f.compiled.steps) do
    if st.lab then
      labs = true
      if C.lab_matches(st.lab, tech) then lab_idle = false
      else f.state.blocked = f.state.blocked or {}; f.state.blocked[i] = true end
    end
  end
  local r = engine.update(f.compiled, f.state, dt, { inputs = inputs, energy = e.energy, free = free, export_room = room })
  if out then
    out.electric_buffer_size = math.max(1, out_cap, out.energy + r.exported)
    out.energy = out.energy + r.exported
    out.power_production = 0
  end

  for k, n in pairs(r.consumed_external) do
    local name, quality = C.split(k)
    local removed
    if k == C.HEAT then
      f.heat.temperature = f.heat.temperature - n / heat_capacity()
      removed = n
    elseif quality == "fluid" then
      local have = f.fluid_stash[k] or 0
      removed = math.min(have, n)
      if math.abs(removed - n) < 1e-6 * math.max(1, n) then removed = n end
      have = have - n
      f.fluid_stash[k] = (have > 1e-9) and have or nil
    else
      local credit = f.credit[k] or 0
      local take = n - credit
      if take > 1e-9 then
        local whole = math.ceil(take - 1e-9)
        local got = inv_in.remove({ name = name, quality = quality, count = whole })
        credit = credit + got - n
        removed = (got == whole) and n or (n - (whole - got))
      else
        credit = credit - n
        removed = n
      end
      if credit < 1e-9 then credit = 0 end
      f.credit[k] = (credit > 0) and credit or nil
    end
    if removed ~= n then
      -- The engine only asked for what the snapshot showed in the same tick, so this cannot happen.
      log("Hyper Factory " .. id .. ": removed " .. removed .. " of " .. n .. " " .. k)
      f.status = "error: input mismatch"
    end
  end
  e.energy = math.max(0, e.energy - r.energy_grid)

  engine.flush(f.state, function(k, n)
    local name, quality = C.split(k)
    if quality == "fluid" then
      local port = f.fluid_out[k]
      if not (port and port.valid) then return 0 end
      return fluid_add(port, { name = name, amount = n, temperature = f.compiled.fluid_temperature[k] }) or 0
    end
    return inv_out.insert({ name = name, quality = quality, count = n })
  end)

  local stats = e.force.get_item_production_statistics(e.surface)
  local fstats = e.force.get_fluid_production_statistics(e.surface)
  for k, n in pairs(r.produced) do flow(stats, fstats, k, n); f.totals.produced[k] = (f.totals.produced[k] or 0) + n end
  for k, n in pairs(r.consumed) do flow(stats, fstats, k, -n); f.totals.consumed[k] = (f.totals.consumed[k] or 0) + n end
  -- Running energy ledger in joules: used = from the grid + free sources + generators + reserve, minus what was lost.
  local en = f.totals.energy
  if not en then en = { used = 0, grid = 0, free = 0, generated = 0, lost = 0 }; f.totals.energy = en end
  en.used = en.used + r.energy; en.grid = en.grid + r.energy_grid; en.free = en.free + free
  en.generated = en.generated + r.generated; en.lost = en.lost + r.energy_lost
  en.exported = (en.exported or 0) + (r.exported or 0)

  -- Finished research units go to the current research (more with lab productivity, the force's and the modules').
  if labs and tech then
    local progress = 0
    local ok, bonus = pcall(function() return e.force.laboratory_productivity_bonus end)
    for i, n in pairs(r.crafts) do
      local st = f.compiled.steps[i]
      if st and st.lab and n > 0 then progress = progress + n * (1 + ((ok and bonus) or 0) + (st.lab_prod or 0)) end
    end
    if progress > 0 then
      local units = math.max(1, tech.research_unit_count or 1)
      e.force.research_progress = math.min(1, (e.force.research_progress or 0) + progress / units)
    end
  end

  local emitted = {}
  if r.energy > 0 then
    for pollutant, perj in pairs(f.compiled.pollution_per_joule) do emitted[pollutant] = r.energy * perj end
  end
  -- Burner steps pollute per craft (their energy is fuel, not electricity).
  for i, n in pairs(r.crafts) do
    for pollutant, v in pairs(f.compiled.steps[i].pollution_per_craft or {}) do emitted[pollutant] = (emitted[pollutant] or 0) + n * v end
  end
  for pollutant, amount in pairs(emitted) do
    if amount > 0 then pcall(function() e.surface.pollute(e.position, amount, e.name) end) end
  end

  -- A power-only factory works when it hands power to the grid.
  local crafted = next(r.crafts) ~= nil or (r.exported or 0) > 0
  if not crafted then
    -- A long recipe (Py breeders run for minutes) is working while its progress grows; progress that only
    -- waits (no fuel, no ingredients, output full) is not work.
    for i, p in pairs(f.state.progress) do if p > (before[i] or 0) + 1e-12 then crafted = true break end end
  end
  if r.satisfaction < 0.999 then f.status = (r.satisfaction <= 0) and "no power" or "low power"
  elseif crafted then f.status = "working"
  elseif next(f.state.pending) then f.status = "output full"
  else f.status = "waiting for input" end
  if warning and not next(r.crafts) then f.status = "wrong temperature: " .. warning end
  if labs and lab_idle and not crafted then f.status = "no matching research" end
  f.last = { energy = r.energy, energy_grid = r.energy_grid, generated = r.generated, free = free, free_used = r.free_used,
             reserve_used = r.reserve_used, energy_lost = r.energy_lost, exported = r.exported, dt = dt, satisfaction = r.satisfaction, crafts = r.crafts,
             produced = r.produced }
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
  -- Buffered fluids cannot become items; they are lost on unpack, like fluid left in a mined machine.
  if f.state then
    for k, n in pairs(f.state.pool) do if not C.is_fluid(k) then local a, b = C.split(k); put(a, b, n) end end
    for k, n in pairs(f.state.pending) do if not C.is_fluid(k) then local a, b = C.split(k); put(a, b, n) end end
  end
  return items
end

local function port_items(f)
  local items = {}
  local inv_in, inv_out = inventories(f)
  -- Per stack, so spoilable items keep their freshness when they leave the ports.
  for _, inv in ipairs({ inv_in or false, inv_out or false }) do
    if inv then
      for slot = 1, #inv do
        local st = inv[slot]
        if st.valid_for_read then
          local spoil = st.spoil_percent
          items[#items + 1] = { name = st.name, quality = st.quality.name, count = st.count, spoil_percent = (spoil and spoil > 0) and spoil or nil }
        end
      end
    end
  end
  return items
end

local function give(items, target, surface, position, force)
  for _, c in ipairs(items) do
    local left = math.floor(c.count or 0)
    if left > 0 and target then left = left - target.insert({ name = c.name, quality = c.quality, count = left, spoil_percent = c.spoil_percent }) end
    while left > 0 do
      local proto = prototypes.item[c.name]
      local n = math.min(left, proto and proto.stack_size or left)
      surface.spill_item_stack({ position = position, stack = { name = c.name, quality = c.quality, count = n, spoil_percent = c.spoil_percent }, enable_looted = true, force = force, allow_belts = false })
      left = left - n
    end
  end
end

local function destroy_ports(f)
  if f.exporter and f.exporter.valid then f.exporter.destroy() end
  f.exporter = nil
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

--- Mined by a player or robot: the building comes back empty. Its plan stays in the library; its machines, modules,
-- buffered items and port contents go to the miner's buffer (or the ground). Buffered fluids are lost.
function F.on_mined(entity, buffer)
  local id = entity.unit_number
  local f = storage.factories[id]
  if not f then return end
  if f.plan then f.plan_ref = F.library_ref(f) end
  local items = port_items(f)
  for _, c in ipairs(owned_items(f)) do items[#items + 1] = c end
  local inv_in, inv_out = inventories(f)
  if inv_in then inv_in.clear() end
  if inv_out then inv_out.clear() end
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
  items[#items + 1] = { name = e.name, quality = "normal", count = 1 }
  local target = player and player.valid and player.get_main_inventory() or nil
  F.forget(id)
  e.destroy({ raise_destroy = true })
  give(items, target, surface, position, force)
  return true
end

--- Tags for a blueprint of this factory: the plan and the machines it needs, not the machines.
function F.blueprint_tags(id)
  local f = storage.factories and storage.factories[id]
  if not (f and f.plan) then return nil end
  local n = f.target or 1
  local needs = {}
  for _, c in ipairs(f.plan.escrow or {}) do needs[#needs + 1] = { name = c.name, quality = c.quality, count = c.count * n } end
  local plan = {}
  for k, v in pairs(f.plan) do if k ~= "contents" then plan[k] = v end end
  local entry = f.plan_ref and L.get(f.entity.force, f.plan_ref.id)
  return { plan = plan, needs = needs, target = n, plan_ref = f.plan_ref, plan_name = entry and entry.name or nil,
           final = f.final, buffer = f.buffer }
end

--- Mark one product as the factory's final product (never limited), or clear the mark with nil.
function F.set_final(id, key)
  local f = storage.factories[id]
  if not (f and f.plan) then return false, "no plan" end
  f.final = key
  return true
end

--- Limit how much of a byproduct (item) the factory may hold, in its output inventory and waiting for room, before the
-- machines making it stop. `n` nil or negative removes the limit. The final product ignores its limit.
function F.set_buffer(id, key, n)
  local f = storage.factories[id]
  if not (f and f.plan) then return false, "no plan" end
  f.buffer = f.buffer or {}
  if n == nil or n < 0 then f.buffer[key] = nil else f.buffer[key] = math.floor(n) end
  if next(f.buffer) == nil then f.buffer = nil end
  return true
end

-- Per update: the room of every limited byproduct is its limit minus what the output inventory already holds.
function F.apply_buffers(f, inv_out)
  local c = f.compiled
  if not c.cap0 then
    c.cap0 = {}
    for k, v in pairs(c.cap) do c.cap0[k] = v end
  end
  for k, v in pairs(c.cap0) do c.cap[k] = v end
  c.cap_out = {}
  for k, limit in pairs(f.buffer or {}) do
    if k ~= f.final and not C.is_fluid(k) then
      local name, quality = C.split(k)
      local room = math.max(0, limit - inv_out.get_item_count({ name = name, quality = quality }))
      if not c.internal[k] then
        if c.cap0[k] then c.cap[k] = room end
      elseif c.spill and c.spill[k] then
        -- Also used inside (fuel, ingredient): the inside use is untouched; only the surplus that leaves is limited.
        c.cap_out[k] = room
      end
    end
  end
end

function F.describe(f)
  if not f.plan then return "Empty frame" end
  local parts = {}
  for _, s in ipairs(f.plan.steps) do parts[#parts + 1] = s.count .. "x " .. (s.mining and ("mining " .. s.mining) or s.recipe) end
  for _, g in ipairs(f.plan.power or {}) do parts[#parts + 1] = g.count .. "x " .. g.name end
  local n = f.target or 1
  return "Packed factory" .. (n > 1 and (" x" .. n) or "") .. ": " .. table.concat(parts, ", ")
end

--- Add power equipment (solar, wind, accumulators, boilers, turbines ...) to a factory's plan, per copy of the plan.
-- Equipment the player already carries is moved into the factory's input port (`player` is optional); anything
-- missing is reported in the factory's status until it is delivered. Returns true, or false and a reason.
function F.add_power(id, spec, player)
  local f = storage.factories[id]
  if not (f and f.plan) then return false, "no plan" end
  local ok, err = C.add_power(f.plan, spec)
  if not ok then return false, err end
  f.fluid_layout = nil   -- the plan changed on purpose, so the ports follow it (relayout below)
  compile(f)
  if not f.compiled then return false, f.status end
  relayout(f)
  local inv_in, inv_out = inventories(f)
  if player and player.valid and inv_in then
    local main = player.get_main_inventory()
    local item, per = P.place_item(spec.name)
    if main and item then
      local want = math.floor(tonumber(spec.count) or 0) * (per or 1) * (f.target or 1)
      local q = spec.quality or "normal"
      local have = main.get_item_count({ name = item, quality = q })
      local take = math.min(want, have)
      if take > 0 then
        local removed = main.remove({ name = item, quality = q, count = take })
        if removed > 0 then inv_in.insert({ name = item, quality = q, count = removed }) end
      end
    end
  end
  F.sync_equipment(f, inv_in, inv_out)
  return true
end

-- Renewable sources need no registering: solar panels, wind turbines and fixed-output generators (KS Power wind) put
-- in the input port join the plan by themselves. Item name -> entity name, built once from the prototypes.
local renewable
local function renewable_items()
  if renewable then return renewable end
  renewable = {}
  local list = prototypes.get_entity_filtered({ { filter = "type", type = { "solar-panel", "electric-energy-interface" } } })
  for name, proto in pairs(list) do
    if not proto.hidden and P.check({ name = name, count = 1 }) then
      local item, per = P.place_item(name)
      if item and (per or 1) == 1 and not renewable[item] then renewable[item] = name end
    end
  end
  return renewable
end

--- Add the renewable equipment found in the input port to the plan (one per copy of the plan for each `target`).
-- Equipment the plan refuses is left alone until the count in the port changes.
function F.auto_renewables(f, inv_in)
  if not (f.plan and inv_in and f.entity and f.entity.valid) then return end
  local map = renewable_items()
  local target = math.max(1, f.target or 1)
  for _, c in pairs(inv_in.get_contents()) do
    local entity = map[c.name]
    local per = entity and math.floor(c.count / target) or 0
    if per >= 1 then
      f.auto_skip = f.auto_skip or {}
      local key = c.name .. "/" .. c.quality
      if f.auto_skip[key] ~= c.count then
        local ok = F.add_power(f.entity.unit_number, { name = entity, count = per, quality = c.quality })
        if not ok then f.auto_skip[key] = c.count end
      end
    end
  end
end

-- Give an item that no copy of the plan uses any more back through the output port (or the ground).
local function hand_back(f, item, q, inv_out)
  if not item or per_copy(f)[C.key(item, q)] then return end
  local k = C.key(item, q)
  local back, remaining = 0, {}
  for _, c in ipairs(f.escrow or {}) do
    if C.key(c.name, c.quality) == k then back = back + c.count else remaining[#remaining + 1] = c end
  end
  f.escrow = remaining
  if back > 0 and f.entity and f.entity.valid then
    local left = back - (inv_out and inv_out.insert({ name = item, quality = q, count = back }) or 0)
    if left > 0 then
      f.entity.surface.spill_item_stack({ position = f.entity.position, stack = { name = item, quality = q, count = left },
        enable_looted = true, force = f.entity.force, allow_belts = false })
    end
  end
end

--- Remove one entry of a factory's power equipment (index in plan.power). Its equipment goes to the output port.
function F.remove_power(id, index)
  local f = storage.factories[id]
  if not (f and f.plan) then return false, "no plan" end
  local entry = f.plan.power and f.plan.power[index]
  local ok, err = C.remove_power(f.plan, index)
  if not ok then return false, err end
  f.fluid_layout = nil
  compile(f)
  if not f.compiled then return false, f.status end
  relayout(f)
  local inv_in, inv_out = inventories(f)
  -- sync_equipment only returns surplus of items the plan still uses, so the removed equipment is handed back here
  -- when nothing else in the plan needs that item.
  if entry then hand_back(f, P.place_item(entry.name), entry.quality or "normal", inv_out) end
  F.sync_equipment(f, inv_in, inv_out)
  return true
end

-- Move what a player carries of the given items (item name, quality, count) into the factory's input port.
local function take_from_player(f, player, wanted)
  local inv_in = inventories(f)
  local main = player and player.valid and player.get_main_inventory()
  if not (main and inv_in) then return end
  for _, w in ipairs(wanted) do
    local take = math.min(w.count, main.get_item_count({ name = w.name, quality = w.quality }))
    if take > 0 then
      local removed = main.remove({ name = w.name, quality = w.quality, count = take })
      if removed > 0 then inv_in.insert({ name = w.name, quality = w.quality, count = removed }) end
    end
  end
end

--- Add lines made by hand (machine + recipe or resource + count) to a factory, per copy of its plan. An empty frame
-- becomes a configured factory. Machines the player carries move into the input port; missing ones show in the status.
-- spec = { machine, quality?, recipe | resource, count, fuel? }. Returns true, or false and a reason.
function F.add_lines(id, specs, player)
  local f = storage.factories[id]
  if not (f and f.entity and f.entity.valid) then return false, "no factory" end
  local fresh = not f.plan
  local plan = f.plan or C.new_plan()
  local before = {}
  for _, c in ipairs(plan.escrow) do before[C.key(c.name, c.quality)] = c.count end
  local ok, err = C.add_lines(plan, specs, f.entity.force)
  if not ok then return false, err end
  if fresh then
    f.plan, f.escrow, f.target, f.multiplier, f.status = plan, {}, 1, 0, "starting"
  end
  f.fluid_layout = nil
  compile(f)
  if not f.compiled then return false, f.status end
  relayout(f)
  -- What this addition costs, per copy of the plan times the multiplier.
  local wanted = {}
  for _, c in ipairs(plan.escrow) do
    local more = c.count - (before[C.key(c.name, c.quality)] or 0)
    if more > 0 then wanted[#wanted + 1] = { name = c.name, quality = c.quality, count = more * (f.target or 1) } end
  end
  take_from_player(f, player, wanted)
  local inv_in, inv_out = inventories(f)
  F.sync_equipment(f, inv_in, inv_out)
  return true
end

--- Remove a line added by hand (index in plan.steps). Its machines go to the output port.
function F.remove_line(id, index)
  local f = storage.factories[id]
  if not (f and f.plan) then return false, "no plan" end
  local step = f.plan.steps[index]
  local ok, err = C.remove_line(f.plan, index, f.entity.valid and f.entity.force or nil)
  if not ok then return false, err end
  f.fluid_layout = nil
  compile(f)
  if not f.compiled then return false, f.status end
  relayout(f)
  local inv_in, inv_out = inventories(f)
  local proto = step and step.spec and prototypes.entity[step.spec.machine]
  if proto then hand_back(f, (P.place_item(proto.name)), step.spec.quality, inv_out) end
  F.sync_equipment(f, inv_in, inv_out)
  return true
end

--- Pause or resume a factory. A paused factory keeps its buffers, machines and ports but does not simulate.
function F.set_paused(id, paused)
  local f = storage.factories[id]
  if not f then return false end
  f.paused = paused and true or nil
  if paused then f.status = "paused" end
  return true
end

--- Short list of every factory of a force, for the management center.
function F.list(force)
  local list = {}
  for id, f in pairs(storage.factories or {}) do
    local e = f.entity
    if e and e.valid and e.force == force then
      list[#list + 1] = { id = id, entity = e, paused = f.paused, status = f.status, plan = f.plan, target = f.target or 1,
                          multiplier = f.multiplier, compiled = f.compiled, plan_ref = f.plan_ref, size = size_of(f), last = f.last }
    end
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  return list
end

function F.owner_of(entity)
  if not (entity and entity.valid) or not storage.factories then return nil end
  if F.BUILDINGS[entity.name] then return entity.unit_number end
  return storage.port_owner[entity.unit_number]
end

return F
