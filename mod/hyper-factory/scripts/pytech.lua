-- Pyanodons TURD (technology upgrades the player picks after research). TURD grants module effects through hidden
-- beacons, swaps recipes and swaps machines, none of which raise an event other mods can hear. Pyanodons
-- publishes the state for Factory Planner through `fp-integration-pyalienlife`; this module reads that same
-- interface (like Super Factory's py-technology.lua) and keeps a per-force snapshot in storage, so that every
-- compile in a multiplayer game reads the same values. The snapshot is refreshed on research events and polled,
-- because a TURD choice is a GUI click in Pyanodons.
local PT = {}

local INTERFACE = "fp-integration-pyalienlife"
local FIELDS = { "speed", "productivity", "consumption", "pollution", "quality" }
PT.FIELDS = FIELDS

local function available()
  local i = remote.interfaces[INTERFACE]
  return i and i.machine_effects and i.recipe_substitutions and i.machine_substitutions
end

local function get(method, field, force_index)
  local ok, data = pcall(remote.call, INTERFACE, method, force_index)
  if ok and type(data) == "table" and data.version == 1 and type(data[field]) == "table" then return data[field] end
  return nil
end

--- A fresh snapshot of one force's TURD state, or nil without Pyanodons.
local function read(force)
  if not available() then return nil end
  local effects = {}
  for machine, values in pairs(get("machine_effects", "effects", force.index) or {}) do
    local e, any = {}, false
    for _, k in ipairs(FIELDS) do
      local v = tonumber(values[k]) or 0
      if v ~= 0 then e[k] = v; any = true end
    end
    if any then effects[machine] = e end
  end
  local recipes = {}
  -- A substitution only matters when the replacement is the one the force can use now.
  for from, to in pairs(get("recipe_substitutions", "substitutions", force.index) or {}) do
    local r = force.recipes[to]
    if r and r.enabled then recipes[from] = to end
  end
  return { effects = effects, recipes = recipes,
           machines = get("machine_substitutions", "substitutions", force.index) or {} }
end

local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

--- Refresh one force's snapshot. Returns true when it changed.
function PT.refresh(force)
  storage.pytech = storage.pytech or {}
  local now = read(force)
  if same(storage.pytech[force.index], now) then return false end
  storage.pytech[force.index] = now
  return true
end

--- Refresh every force; returns the list of forces whose TURD state changed.
function PT.refresh_all()
  local changed = {}
  for _, force in pairs(game.forces) do
    if PT.refresh(force) then changed[#changed + 1] = force end
  end
  return changed
end

function PT.state(force)
  return force and storage.pytech and storage.pytech[force.index] or nil
end

--- TURD module effects a machine of this name gets in this force ({} when none).
function PT.effects(force, machine)
  local st = PT.state(force)
  return st and st.effects[machine] or {}
end

--- Live read used when a plan is captured from real machines: the effects already inside their numbers.
function PT.live_effects(force, machine)
  local st = read(force)
  return st and st.effects[machine] or {}
end

function PT.recipe(force, recipe)
  local st = PT.state(force)
  return st and st.recipes[recipe] or recipe
end

function PT.machine(force, machine)
  local st = PT.state(force)
  return st and st.machines[machine] or machine
end

return PT
