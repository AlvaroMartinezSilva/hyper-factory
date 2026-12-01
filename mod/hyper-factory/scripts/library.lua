-- Plan library, one per force. Plans come from the compressor, a Factory Planner import, a blueprint or lines added
-- by hand, and are bound to empty buildings. Editing a plan adds a version; a building keeps the version it was bound
-- to (its own copy) until it is updated, so deleting or editing a plan never stops a running building.
local C = require("scripts.compiler")
local SIZES = require("scripts.sizes")

local L = {}
L.KEEP_VERSIONS = 10   -- older versions are dropped; buildings bound to them keep their own copy

local function lib(force)
  storage.libraries = storage.libraries or {}
  local index = type(force) == "number" and force or force.index
  local l = storage.libraries[index]
  if not l then
    l = { next_id = 0, plans = {} }
    storage.libraries[index] = l
  end
  return l
end

-- Library plans never carry items: `contents` are what sat inside compressed machines and went to the player.
local function clean(plan)
  local p = C.copy(plan)
  p.contents = {}
  return p
end

local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

function L.add(force, name, plan, source)
  local l = lib(force)
  l.next_id = l.next_id + 1
  local id = l.next_id
  l.plans[id] = { id = id, name = (name and name ~= "") and name or ("Plan " .. id), source = source or "by hand",
                  created = game.tick, versions = { { n = 1, plan = clean(plan), tick = game.tick } } }
  return id
end

function L.get(force, id) return id and lib(force).plans[id] or nil end

--- The latest plan of an entry and its version number.
function L.latest(entry)
  local v = entry.versions[#entry.versions]
  return v.plan, v.n
end

--- A plan by id and version number (latest when nil). Returns plan, n or nil.
function L.plan(force, id, n)
  local e = L.get(force, id)
  if not e then return nil end
  if not n then return L.latest(e) end
  for _, v in ipairs(e.versions) do if v.n == n then return v.plan, n end end
  return nil
end

--- Entries sorted by id, optionally only those whose name contains `query` (plain text, any case).
function L.list(force, query)
  local out = {}
  local q = query and query ~= "" and query:lower() or nil
  for _, e in pairs(lib(force).plans) do
    if not q or e.name:lower():find(q, 1, true) then out[#out + 1] = e end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

function L.count(force) return table_size(lib(force).plans) end

--- Find an entry holding exactly this plan. Tries `ref` ({ id, n }) first. Returns id, n or nil.
function L.find(force, plan, ref)
  local p = clean(plan)
  if ref and ref.id then
    local rp = L.plan(force, ref.id, ref.n)
    if rp and same(rp, p) then return ref.id, ref.n end
  end
  for _, e in ipairs(L.list(force)) do
    for i = #e.versions, 1, -1 do
      if same(e.versions[i].plan, p) then return e.id, e.versions[i].n end
    end
  end
  return nil
end

--- The entry holding this plan, added under `name` when there is none. Returns { id, n }.
function L.ensure(force, plan, name, source, ref)
  local id, n = L.find(force, plan, ref)
  if not id then id, n = L.add(force, name, plan, source), 1 end
  return { id = id, n = n }
end

function L.rename(force, id, name)
  local e = L.get(force, id)
  if not e then return false, "no such plan" end
  name = name and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
  if name == "" then return false, "the name is empty" end
  e.name = name
  return true
end

function L.copy(force, id)
  local e = L.get(force, id)
  if not e then return nil, "no such plan" end
  return L.add(force, e.name .. " (copy)", (L.latest(e)), e.source)
end

function L.delete(force, id)
  local l = lib(force)
  if not l.plans[id] then return false, "no such plan" end
  l.plans[id] = nil
  return true
end

--- Change a plan: `edit(plan)` works on a copy of the latest version and returns true or nil, reason. On success the
-- copy becomes a new version. Returns the new version number, or nil and a reason.
function L.edit(force, id, edit)
  local e = L.get(force, id)
  if not e then return nil, "no such plan" end
  local plan, n = L.latest(e)
  local p = C.copy(plan)
  local ok, err = edit(p)
  if not ok then return nil, err end
  e.versions[#e.versions + 1] = { n = n + 1, plan = clean(p), tick = game.tick }
  while #e.versions > L.KEEP_VERSIONS do table.remove(e.versions, 1) end
  return n + 1
end

local function empty(plan) return #plan.steps == 0 and not (plan.power and #plan.power > 0) end
L.empty = empty

--- Compile a plan for display (rates, fluids). Returns compiled or nil, reason.
function L.compile(plan, force)
  if empty(plan) then return nil, "no lines yet" end
  return C.build(plan, 60, 4, 0, force)
end

--- The smallest building a compiled plan fits on: its fluid inputs and outputs must fit the edges.
-- Returns the size entry, or nil and a reason.
function L.smallest(compiled)
  local fin, fout = #compiled.fluids_in, #compiled.fluids_out
  for _, s in ipairs(SIZES) do
    if fin <= s.fluids and fout <= s.fluids then return s end
  end
  local big = SIZES[#SIZES]
  return nil, string.format("needs %d input and %d output fluids; the %s building fits %d each", fin, fout, big.label:lower(), big.fluids)
end

--- Whether a compiled plan fits a building size entry. Returns true, or false and a reason.
function L.fits(compiled, size)
  local fin, fout = #compiled.fluids_in, #compiled.fluids_out
  if fin <= size.fluids and fout <= size.fluids then return true end
  local s = L.smallest(compiled)
  return false, string.format("needs %d input and %d output fluids; a %s building fits %d each%s", fin, fout,
    size.label:lower(), size.fluids, s and (", use a " .. s.label:lower() .. " one") or "")
end

--- Net flows of a compiled plan per minute: products leave the factory, ingredients must be fed. Lists of
-- { key, rate } sorted by rate, largest first.
function L.flows(compiled)
  local prod, cons = {}, {}
  for _, st in ipairs(compiled.steps) do
    for _, p in ipairs(st.products) do prod[p.key] = (prod[p.key] or 0) + st.rate * 3600 * p.expected end
    for _, i in ipairs(st.ingredients) do cons[i.key] = (cons[i.key] or 0) + st.rate * 3600 * i.amount end
  end
  local keys = {}
  for k in pairs(prod) do keys[k] = true end
  for k in pairs(cons) do keys[k] = true end
  local products, ingredients = {}, {}
  for k in pairs(keys) do
    if k ~= C.HEAT then
      local net = (prod[k] or 0) - (cons[k] or 0)
      if net > 1e-6 then products[#products + 1] = { key = k, rate = net }
      elseif net < -1e-6 then ingredients[#ingredients + 1] = { key = k, rate = -net } end
    end
  end
  local function order(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.key < b.key end
  table.sort(products, order)
  table.sort(ingredients, order)
  return products, ingredients
end

--- A default name for a plan: its main product, else its first line.
function L.default_name(plan, force)
  local compiled = L.compile(plan, force)
  if compiled then
    local products = L.flows(compiled)
    if products[1] then return ((C.split(products[1].key)):match("^[^#]+")) end
  end
  local s = plan.steps[1]
  return s and (s.recipe or s.mining) or nil
end

return L
