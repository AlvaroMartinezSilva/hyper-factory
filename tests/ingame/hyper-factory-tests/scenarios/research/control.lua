-- Research after compression: recipe productivity and mining productivity researched while a factory is already
-- placed must reach it, like they reach the native machines. A native assembler and drill are compared with
-- identical ones compressed into a factory, before and after.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg) check(math.abs(a - b) <= 1e-6 * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local RECIPE = "iron-gear-wheel"

local function product(st, key)
  for _, x in ipairs(st.products) do if x.key == key then return x.expected end end
end

local function steps()
  local info = remote.call(HF, "info", storage.id)
  check(info.compiled, "compiled: " .. tostring(info.status))
  local craft, mine
  for _, st in ipairs(info.compiled.steps) do
    if st.recipe == RECIPE then craft = st elseif st.recipe and st.recipe:find("^mine:") then mine = st end
  end
  check(craft and mine, "both steps compiled")
  return craft, mine
end

local function compare(label)
  local craft, mine = steps()
  local a, d = storage.assembler, storage.drill
  say(string.format("%s assembler productivity_bonus=%.4f drill productivity_bonus=%.4f", label, a.productivity_bonus, d.productivity_bonus))
  -- LuaEntity.productivity_bonus is the machine's own; the recipe's researched bonus is added by the game on top
  -- (measured here: 0 with 0.3 researched). A drill's includes the force's mining productivity.
  local recipe_bonus = a.force.recipes[RECIPE].productivity_bonus
  near(product(craft, "iron-gear-wheel/normal"), 1 + a.productivity_bonus + recipe_bonus, label .. " gears per craft")
  near(product(mine, "iron-ore/normal"), 1 + d.productivity_bonus, label .. " ore per mining cycle")
  near(craft.rate, a.crafting_speed / (prototypes.recipe[RECIPE].energy * 60), label .. " crafts per tick")
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  for _, x0 in pairs({ -30, -10 }) do
    for x = x0 - 3, x0 + 2 do
      for y = 7, 12 do s.create_entity({ name = "iron-ore", position = { x + 0.5, y + 0.5 }, amount = 100000 }) end
    end
  end
  storage.assembler = s.create_entity({ name = "assembling-machine-2", position = { -30.5, 0.5 }, force = "player", recipe = RECIPE })
  storage.drill = s.create_entity({ name = "electric-mining-drill", position = { -30.5, 10.5 }, force = "player" })
  s.create_entity({ name = "assembling-machine-2", position = { -10.5, 0.5 }, force = "player", recipe = RECIPE })
  s.create_entity({ name = "electric-mining-drill", position = { -10.5, 10.5 }, force = "player" })
end)

script.on_event(defines.events.on_tick, function(ev)
  local force = game.forces.player
  if ev.tick == 1 then
    local tags, errs = remote.call(HF, "compress_area", 1, { { -14, -4 }, { -6, 14 } }, "player")
    check(tags, "compress failed: " .. serpent.line(errs))
    storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
    compare("BEFORE")
  elseif ev.tick == 2 then
    -- Research: a real mining productivity technology, and a recipe productivity bonus with its event.
    force.technologies["mining-productivity-1"].researched = true
    force.recipes[RECIPE].productivity_bonus = 0.3
    force.technologies["automation"].researched = true
  elseif ev.tick == 3 then
    check(force.mining_drill_productivity_bonus > 0, "mining productivity researched")
    compare("AFTER")
    force.technologies["mining-productivity-1"].researched = false -- on_research_reversed
  elseif ev.tick == 4 then
    compare("REVERSED")
    -- Measure the native assembler with the researched 30%: gears made per craft (2 plates each).
    storage.assembler.insert({ name = "iron-plate", count = 100 })
  elseif ev.tick > 4 and ev.tick < 1500 then
    storage.assembler.energy = 1e9
  elseif ev.tick == 1500 then
    local a = storage.assembler
    local left = a.get_inventory(defines.inventory.crafter_input).get_item_count("iron-plate")
    local crafts = (100 - left) / 2 - (a.is_crafting() and 1 or 0)
    local gears = a.get_inventory(defines.inventory.crafter_output).get_item_count("iron-gear-wheel")
    say(string.format("MEASURED native %d crafts gave %d gears (%.3f per craft)", crafts, gears, gears / crafts))
    check(crafts >= 20 and math.abs(gears - 1.3 * crafts) <= 1, "the game adds the recipe's researched bonus: " .. gears .. " gears for " .. crafts .. " crafts")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
