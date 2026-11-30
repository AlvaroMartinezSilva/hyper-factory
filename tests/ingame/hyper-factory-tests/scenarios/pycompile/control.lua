-- Pyanodons coverage: for every recipe, build one machine that can craft it, try to compile it, and count
-- the reasons for rejection. Machines that need a module get the first module they accept, like a player would.
-- This measures what fraction of Py recipes a Hyper Factory can run today.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end

-- Best machine a player could use: electric assembling machine, then electric furnace, then anything.
local function machine_for(recipe)
  local best, best_rank
  for _, cat in pairs(recipe.categories or { recipe.category }) do
    for _, m in pairs(prototypes.get_entity_filtered({ { filter = "crafting-category", crafting_category = cat } })) do
      if (m.type == "assembling-machine" or m.type == "furnace") and m.items_to_place_this and m.items_to_place_this[1] then
        local rank = (m.electric_energy_source_prototype and 0 or 2) + (m.type == "furnace" and 1 or 0)
        if not best_rank or rank < best_rank or (rank == best_rank and m.name < best.name) then best, best_rank = m, rank end
      end
    end
  end
  return best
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

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered({ area = { { -40, -40 }, { 40, 40 } } })) do if e.type ~= "character" then e.destroy() end end
  local force = game.forces.player
  force.enable_all_recipes()
  local total, ok, no_machine, reasons, examples = 0, 0, 0, {}, {}
  local names = {}
  for name, r in pairs(prototypes.recipe) do
    if not r.hidden then names[#names + 1] = name end
  end
  table.sort(names)
  for _, name in ipairs(names) do
    local r = prototypes.recipe[name]
    total = total + 1
    local mp = machine_for(r)
    if not mp then
      no_machine = no_machine + 1
    else
      local e = s.create_entity({ name = mp.name, position = { 0, 0 }, force = force })
      local reason
      if not e then reason = "could not place machine"
      elseif e.type == "furnace" then
        -- A furnace picks its recipe from its input; untestable here without running it. Counted apart.
        reason = (e.prototype.electric_energy_source_prototype and "electric" or "fuel") .. " furnace (recipe set by smelting, not tested here)"
        e.destroy()
      else
        local set = pcall(function() e.set_recipe(name) end)
        if not set or not e.get_recipe() then
          reason = "machine refuses recipe"
        else
          pcall(modules_for, e)
          -- Fluid-powered machines get their filtered fluid (hot) or natural gas, like a player filling them once.
          local fsrc = e.prototype.fluid_energy_source_prototype
          if fsrc then
            local fb = fsrc.fluid_box
            local name = fb and fb.filter and fb.filter.name or "natural-gas"
            local fp = prototypes.fluid[name]
            pcall(e.insert_fluid, { name = name, amount = 100, temperature = fsrc.burns_fluid and fp.default_temperature or fp.max_temperature })
          end
          -- Burner machines get the first fuel they accept, like a player fuelling them once.
          if e.burner and e.burner.inventory then
            -- The fuel inventory itself rejects fuels of the wrong category.
            for iname in pairs(prototypes.get_item_filtered({ { filter = "fuel" } })) do
              local ok, n = pcall(e.burner.inventory.insert, { name = iname, count = 1 })
              if ok and n == 1 then break end
            end
          end
          local box = e.bounding_box
          local area = { { box.left_top.x - 0.5, box.left_top.y - 0.5 }, { box.right_bottom.x + 0.5, box.right_bottom.y + 0.5 } }
          local plan, errors = remote.call(HF, "compile_area", 1, area, force.name)
          if plan then ok = ok + 1
          else
            reason = (errors and errors[1] or "?"):gsub("^[^:]+ at %-?%d+,%-?%d+: ", ""):gsub("recipe [^ ]+ ", "")
            reason = reason:gsub("uses spoilable [^ ]+", "uses spoilable X"):gsub("produces spoilable [^ ]+", "produces spoilable X")
            reason = reason:gsub("speed [%d.]+ of [%d.]+", "speed ~0"):gsub("[%w-]+ is made at", "X is made at")
            reason = reason:gsub("needs [%w-]+ at incompatible", "needs X at incompatible"):gsub("uses %S+ %S+ %(not", "uses X (not")
            reason = reason:gsub("produces %S+ %S+ %(only", "produces X (only")
          end
        end
        e.destroy()
      end
      if reason then
        reasons[reason] = (reasons[reason] or 0) + 1
        examples[reason] = examples[reason] or name
      end
    end
  end
  local list = {}
  for k, v in pairs(reasons) do list[#list + 1] = { k, v } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  say(string.format("COVERAGE recipes=%d compile_ok=%d (%.1f%%) no_crafting_machine=%d", total, ok, 100 * ok / total, no_machine))
  for _, x in ipairs(list) do say(string.format("REJECT %5d  %s  (e.g. %s)", x[2], x[1], examples[x[1]])) end
  say("ASSERTIONS PASSED")
  storage.done = true
end)

script.on_event(defines.events.on_tick, function()
  if storage.done then script.finish_test(true) end
end)
