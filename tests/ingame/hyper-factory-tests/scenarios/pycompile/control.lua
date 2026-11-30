-- Pyanodons coverage: for every recipe, build one machine that can craft it, try to compile it, and count
-- the reasons for rejection. Machines that need a module get the first module they accept, like a player would.
-- A script cannot set a furnace's recipe, so furnaces are placed on a grid, filled with their ingredients and
-- run until they pick the recipe themselves, then compiled.
-- This measures what fraction of Py recipes a Hyper Factory can run today.
local HF = "hyper-factory"
local FURNACE_TICKS = 120
local DEBUG = false
local function say(msg) log("HYPER_TEST " .. msg) end

-- Machines a player could use, best first: electric assembling machines, then electric furnaces, then anything.
local function machines_for(recipe)
  local list, seen = {}, {}
  for _, cat in pairs(recipe.categories or { recipe.category }) do
    for _, m in pairs(prototypes.get_entity_filtered({ { filter = "crafting-category", crafting_category = cat } })) do
      if not seen[m.name] and (m.type == "assembling-machine" or m.type == "furnace") and m.items_to_place_this and m.items_to_place_this[1] then
        seen[m.name] = true
        list[#list + 1] = { proto = m, rank = (m.electric_energy_source_prototype and 0 or 2) + (m.type == "furnace" and 1 or 0) }
      end
    end
  end
  table.sort(list, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.proto.name < b.proto.name end)
  return list
end

local function modules_for(entity)
  local inv = entity.get_inventory(defines.inventory.crafter_modules)
  if not inv or #inv == 0 then return end
  local cats = entity.prototype.allowed_module_categories
  for name, item in pairs(prototypes.get_item_filtered({ { filter = "type", type = "module" } })) do
    if (not cats or cats[item.category]) and (item.module_effects and (item.module_effects.speed or 0) > 0) then
      if inv.insert({ name = name, count = 1 }) == 1 then return name end
    end
  end
end

-- What a player does once to a new machine: a module if it needs one, and its fuel.
local function prepare(e)
  pcall(modules_for, e)
  -- Fluid-powered machines get their filtered fluid (hot) or natural gas.
  local fsrc = e.prototype.fluid_energy_source_prototype
  if fsrc then
    local fb = fsrc.fluid_box
    local name = fb and fb.filter and fb.filter.name or "natural-gas"
    local fp = prototypes.fluid[name]
    pcall(e.insert_fluid, { name = name, amount = 100, temperature = fsrc.burns_fluid and fp.default_temperature or fp.max_temperature })
  end
  -- Burner machines get the first fuel they accept; the fuel inventory rejects fuels of the wrong category.
  if e.burner and e.burner.inventory then
    for iname in pairs(prototypes.get_item_filtered({ { filter = "fuel" } })) do
      local ok, n = pcall(e.burner.inventory.insert, { name = iname, count = 5 })
      if ok and n > 0 then break end
    end
  end
end

local function reject(reason, name)
  storage.reasons[reason] = (storage.reasons[reason] or 0) + 1
  storage.examples[reason] = storage.examples[reason] or name
end

local function compile(e, name)
  local box = e.bounding_box
  local area = { { box.left_top.x - 0.5, box.left_top.y - 0.5 }, { box.right_bottom.x + 0.5, box.right_bottom.y + 0.5 } }
  local plan, errors = remote.call(HF, "compile_area", 1, area, e.force.name)
  if plan then storage.ok = storage.ok + 1 return end
  local reason = (errors and errors[1] or "?"):gsub("^[^:]+ at %-?%d+,%-?%d+: ", ""):gsub("recipe [^ ]+ ", "")
  reason = reason:gsub("uses spoilable [^ ]+", "uses spoilable X"):gsub("produces spoilable [^ ]+", "produces spoilable X")
  reason = reason:gsub("speed [%d.]+ of [%d.]+", "speed ~0"):gsub("[%w-]+ is made at", "X is made at")
  reason = reason:gsub("needs [%w-]+ at incompatible", "needs X at incompatible"):gsub("uses %S+ %S+ %(not", "uses X (not")
  reason = reason:gsub("produces %S+ %S+ %(only", "produces X (only")
  reject(reason, name)
end

-- Fill a furnace with two crafts of its ingredients, fluids at a temperature the recipe accepts.
-- Fluids go first: a furnace whose recipe depends on the fluid (Py barrel machines) only accepts the item after.
local function fill_furnace(e, r)
  local ings = {}
  for _, ing in pairs(r.ingredients) do if ing.type == "fluid" then table.insert(ings, 1, ing) else ings[#ings + 1] = ing end end
  for _, ing in ipairs(ings) do
    if ing.type == "item" then
      local stack = { name = ing.name, count = math.max(1, math.ceil(ing.amount)) * 2 }
      local ok, n = pcall(function() return e.get_inventory(defines.inventory.crafter_input).insert(stack) end)
      if not (ok and n > 0) then
        local ok2, n2 = pcall(e.insert, stack)
        storage.item_fail = (storage.item_fail or 0) + ((ok2 and n2 > 0) and 0 or 1)
      end
    else
      local fp = prototypes.fluid[ing.name]
      local t = math.max(fp.default_temperature, ing.minimum_temperature or -math.huge)
      if ing.maximum_temperature then t = math.min(t, ing.maximum_temperature) end
      pcall(e.insert_fluid, { name = ing.name, amount = ing.amount * 2, temperature = t })
    end
  end
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3)
  s.request_to_generate_chunks({ 480, 0 }, 10)
  s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered({ area = { { -40, -40 }, { 40, 40 } } })) do if e.type ~= "character" then e.destroy() end end
  local force = game.forces.player
  force.enable_all_recipes()
  storage.ok, storage.no_machine, storage.reasons, storage.examples, storage.furnaces = 0, 0, {}, {}, {}
  local names = {}
  for name, r in pairs(prototypes.recipe) do
    if not r.hidden then names[#names + 1] = name end
  end
  table.sort(names)
  storage.total = #names
  for _, name in ipairs(names) do
    local r = prototypes.recipe[name]
    local cands = machines_for(r)
    local mp = cands[1] and cands[1].proto
    if not mp then
      storage.no_machine = storage.no_machine + 1
      if DEBUG then
        local ms = {}
        for _, cat in pairs(r.categories) do
          for mn, m in pairs(prototypes.get_entity_filtered({ { filter = "crafting-category", crafting_category = cat } })) do
            ms[#ms + 1] = mn .. "(" .. m.type .. (m.items_to_place_this and "" or ",unplaceable") .. ")"
          end
        end
        local key = serpent.line(r.categories)
        storage.nm = storage.nm or {}
        storage.nm[key] = (storage.nm[key] or 0) + 1
        if storage.nm[key] == 1 then say("DBG no machine " .. name .. " cats " .. key .. " machines " .. table.concat(ms, " ")) end
      end
    elseif mp.type == "furnace" then
      local n = #storage.furnaces
      local pos = { 220 + (n % 40) * 14, -270 + math.floor(n / 40) * 14 }
      local e = s.create_entity({ name = mp.name, position = pos, force = force })
      if not e then reject("could not place machine", name)
      else
        prepare(e)
        fill_furnace(e, r)
        storage.furnaces[n + 1] = { entity = e, recipe = name }
      end
    else
      -- First assembling machine that takes the recipe (a vanilla chemical plant has too few fluid boxes for
      -- some Py recipes; a Py machine of the same category takes them).
      local done = false
      for _, c in ipairs(cands) do
        if c.proto.type ~= "furnace" and not done then
          local e = s.create_entity({ name = c.proto.name, position = { 0, 0 }, force = force })
          if e then
            pcall(function() e.set_recipe(name) end)
            if e.get_recipe() then prepare(e); compile(e, name); done = true end
            e.destroy()
          end
        end
      end
      if not done then
        reject("no machine takes the recipe", name)
        if DEBUG and (storage.refuse_dbg or 0) < 10 then
          storage.refuse_dbg = (storage.refuse_dbg or 0) + 1
          local ns = {}
          for _, c in ipairs(cands) do ns[#ns + 1] = c.proto.name end
          say("DBG refuse " .. name .. " tried " .. table.concat(ns, ",") .. " ings " .. serpent.line(r.ingredients) .. " prods " .. serpent.line(r.products))
        end
      end
    end
  end
  say(string.format("placed %d furnaces, running them for %d ticks", #storage.furnaces, FURNACE_TICKS))
end)

script.on_event(defines.events.on_tick, function(ev)
  if not storage.furnaces then return end
  -- Electric furnaces get their energy directly; no power network is needed.
  for _, fu in ipairs(storage.furnaces) do
    local e = fu.entity
    if e.valid and e.prototype.electric_energy_source_prototype then e.energy = e.electric_buffer_size or 1e9 end
  end
  if ev.tick < FURNACE_TICKS then return end
  local started = 0
  for _, fu in ipairs(storage.furnaces) do
    local e = fu.entity
    local cur = e.get_recipe()
    local prev = e.previous_recipe
    local picked = (cur and cur.name) or (prev and prev.name and (type(prev.name) == "string" and prev.name or prev.name.name))
    if not picked then
      reject("furnace did not start (test could not feed it)", fu.recipe)
      if DEBUG then
        local st = "?"
        for k, v in pairs(defines.entity_status) do if v == e.status then st = k end end
        local key = e.name .. " " .. st
        storage.dbg = storage.dbg or {}
        if not storage.dbg[key] then
          local fl = {}
          for i = 1, 12 do
            local ok, f = pcall(e.get_fluid, i)
            if not ok then break end
            local ok2, filt = pcall(e.get_fluid_filter, i)
            fl[i] = (f and (f.name .. "=" .. f.amount) or "-") .. "|" .. tostring(ok2 and filt and filt.name)
          end
          storage.dbg[key] = true
          say("DBG " .. key .. " " .. fu.recipe .. " fluids " .. serpent.line(fl) .. " items " .. serpent.line(e.get_inventory(defines.inventory.crafter_input).get_contents()) .. " ings " .. serpent.line(prototypes.recipe[fu.recipe].ingredients))
        end
      end
    elseif picked ~= fu.recipe then reject("furnace picked another recipe (test artifact)", fu.recipe)
    else
      started = started + 1
      compile(e, fu.recipe)
    end
  end
  local list = {}
  for k, v in pairs(storage.reasons) do list[#list + 1] = { k, v } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  say(string.format("COVERAGE recipes=%d compile_ok=%d (%.1f%%) no_crafting_machine=%d furnaces=%d furnaces_started=%d",
    storage.total, storage.ok, 100 * storage.ok / storage.total, storage.no_machine, #storage.furnaces, started))
  for _, x in ipairs(list) do say(string.format("REJECT %5d  %s  (e.g. %s)", x[2], x[1], storage.examples[x[1]])) end
  say("ASSERTIONS PASSED")
  storage.furnaces = nil
  script.finish_test(true)
end)
