-- Pyanodons research after compression. A machine runs natively; an identical one is compressed into a factory.
-- Then, with the factory already placed, recipe productivity is researched and a TURD upgrade that changes that
-- machine's speed is chosen (Pyanodons applies it through a hidden beacon on the native machine). The factory's
-- crafts per tick and products per craft must follow the native machine, before and after.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg) check(math.abs(a - b) <= 1e-6 * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local RESEARCH_BONUS = 0.15

local function simple_products(r)
  if #r.products == 0 then return false end
  for _, p in pairs(r.products) do
    if p.type ~= "item" and p.type ~= "fluid" then return false end
  end
  for _, i in pairs(r.ingredients) do
    if i.type ~= "item" and i.type ~= "fluid" then return false end
  end
  return true
end

-- A recipe the machine can make, preferring its fixed recipe.
local function recipe_for(proto)
  if proto.fixed_recipe then return prototypes.recipe[proto.fixed_recipe.name or proto.fixed_recipe] end
  local names = {}
  for name, r in pairs(prototypes.recipe) do
    if not r.hidden and (r.maximum_productivity or 0) > 0 and simple_products(r) then
      for _, cat in ipairs(r.categories) do
        if proto.crafting_categories[cat] then names[#names + 1] = name break end
      end
    end
  end
  table.sort(names)
  return names[1] and prototypes.recipe[names[1]]
end

-- Farms and breeders stop without their creature module: give a machine the first speed module it takes,
-- as a player would (docs/PY_MODULE_CENSUS.md).
function add_module(e)
  local inv = e.get_inventory(defines.inventory.crafter_modules)
  if not inv or #inv == 0 then return end
  local cats = e.prototype.allowed_module_categories
  local names = {}
  for name, item in pairs(prototypes.get_item_filtered({ { filter = "type", type = "module" } })) do
    if (not cats or cats[item.category]) and item.module_effects and (item.module_effects.speed or 0) > 0 then names[#names + 1] = name end
  end
  table.sort(names)
  for _, name in ipairs(names) do
    if inv.insert({ name = name, count = 1 }) == 1 then return name end
  end
end

-- A TURD upgrade whose only effect is module effects with a speed change, on an electric assembling machine
-- that runs without a module of its own.
local function pick()
  remote.call("fp-integration-pyalienlife", "recipe_substitutions", 1) -- makes Pyanodons materialize TURD effects
  local ups = remote.call("pywiki_turd_page", "get_tech_upgrades")
  local masters = {}
  for name in pairs(ups) do masters[#masters + 1] = name end
  table.sort(masters)
  for _, master in ipairs(masters) do
    local up = ups[master]
    local subs = {}
    for name in pairs(up.sub_techs or {}) do subs[#subs + 1] = name end
    table.sort(subs)
    for _, sub in ipairs(subs) do
      local only_effects, speed = true, false
      for _, eff in pairs(up.sub_techs[sub].effects or {}) do
        if eff.type == "recipe-replacement" or eff.type == "machine-replacement" then only_effects = false
        elseif eff.type ~= "module-effects" then -- unlock-recipe: harmless here
        elseif (eff.speed or 0) ~= 0 and (eff.quality or 0) == 0 then speed = true end
      end
      if only_effects and speed then
        local ents = {}
        for n in pairs(up.affected_entities or {}) do ents[#ents + 1] = n end
        table.sort(ents)
        for _, n in ipairs(ents) do
          local p = prototypes.entity[n]
          if p and p.type == "assembling-machine" and p.electric_energy_source_prototype and p.items_to_place_this
            and p.items_to_place_this[1] and (p.module_inventory_size or 0) >= 0 then
            local r = recipe_for(p)
            -- Farms and breeders stop without their creature module: skip them.
            local probe = r and game.surfaces.nauvis.create_entity({ name = n, position = { 0, 40 }, force = "player" })
            local runs = false
            if probe then
              pcall(probe.set_recipe, r.name)
              add_module(probe)
              runs = (probe.crafting_speed or 0) >= 0.5 * (p.get_crafting_speed() or 1)
              probe.destroy()
            end
            if runs then return master, sub, p, r end
            say("skip " .. master .. "/" .. sub .. " " .. n .. " recipe=" .. tostring(r and r.name) .. " runs=" .. tostring(runs))
          else
            say("skip " .. master .. "/" .. sub .. " " .. n .. " type=" .. tostring(p and p.type))
          end
        end
      end
    end
  end
end

local function machine(s, name, recipe, x)
  local e = assert(s.create_entity({ name = name, position = { x, 0 }, force = "player", raise_built = true }), "place " .. name)
  e.set_recipe(recipe)
  say(name .. " module " .. tostring(add_module(e)))
  return e
end

local function compiled_step()
  local info = remote.call(HF, "info", storage.id)
  check(info.compiled, "factory compiled: " .. tostring(info.status))
  return info.compiled.steps[1]
end

-- Products per craft for productivity `prod`, the way the engine counts them.
local function expected(p, prod)
  local base = p.amount or ((p.amount_min or 0) + (p.amount_max or 0)) / 2
  local sp = p.shared_probability
  local share = sp and math.max(0, (sp.max or 1) - (sp.min or 0)) or 1
  local prob = (p.independent_probability or p.probability or 1) * share
  return prob * (base + (p.extra_count_fraction or 0) + math.max(0, base - (p.ignored_by_productivity or 0)) * prod)
end

-- The native machine against the factory: crafts per tick and the first product per craft.
local function compare(label)
  local e, r = storage.native, prototypes.recipe[storage.recipe]
  local st = compiled_step()
  local rec = e.force.recipes[storage.recipe]
  local eff = e.effects or {}
  say(string.format("%s native speed=%.6f productivity_bonus=%.6f effects=%s recipe_bonus=%.4f", label, e.crafting_speed,
    e.productivity_bonus, serpent.line(eff), rec.productivity_bonus))
  near(st.rate, e.crafting_speed / (r.energy * 60), label .. " crafts per tick")
  local p = r.products[1]
  local key = p.name .. "/" .. (p.type == "fluid" and "fluid" or "normal")
  local got
  for _, x in ipairs(st.products) do if x.key == key then got = x.expected end end
  check(got, label .. " product " .. key .. " in " .. serpent.line(st.products))
  -- The machine's productivity: its own effects plus the recipe research, capped by the recipe.
  local prod = math.min(math.max(0, eff.productivity or 0) + rec.productivity_bonus, r.maximum_productivity or math.huge)
  near(got, expected(p, prod), label .. " " .. p.name .. " per craft")
  return st
end

script.on_event(defines.events.on_tick, function(ev)
  local s = game.surfaces.nauvis
  if ev.tick == 1 then
    -- After Pyanodons' own on_init.
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
    local master, sub, proto, r = pick()
    check(master, "found a TURD upgrade with a speed effect")
    storage.master, storage.sub, storage.recipe = master, sub, r.name
    say("TURD " .. master .. " / " .. sub .. " on " .. proto.name .. " making " .. r.name)
    storage.native = machine(s, proto.name, r.name, -30.5)
    machine(s, proto.name, r.name, -10.5)
    local tags, errs = remote.call(HF, "compress_area", 1, { { -16, -6 }, { -5, 6 } }, "player")
    check(tags, "compress failed: " .. serpent.line(errs))
    storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
    storage.before = compare("BEFORE").rate
  elseif ev.tick == 2 then
    local force = game.forces.player
    force.recipes[storage.recipe].productivity_bonus = RESEARCH_BONUS
    -- Researching the TURD master technology raises on_research_finished; then the upgrade is chosen, as the
    -- confirm button in Pyanodons' window does (a player-like table is enough for its messages).
    force.technologies[storage.master].researched = true
    remote.call("pywiki_turd_page", "new_turd", { skip_gui = true, master_tech_name = storage.master, sub_tech_name = storage.sub,
      player = { force = force, name = "test", color = { r = 1, g = 1, b = 1 } } })
    local turd = remote.call("fp-integration-pyalienlife", "machine_effects", force.index).effects[storage.native.name]
    say("TURD effects now " .. serpent.line(turd))
    check(turd and (turd.speed or 0) ~= 0, "the TURD changes the machine's speed")
  elseif ev.tick == 2 + 400 then
    -- The factory follows the TURD within one poll (300 ticks) and the research at once.
    local after = compare("AFTER").rate
    check(math.abs(after - storage.before) > 1e-9, "the speed changed: " .. storage.before .. " -> " .. after)
    say(string.format("RESULT crafts per tick %.6f -> %.6f, recipe research %.2f", storage.before, after, RESEARCH_BONUS))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
