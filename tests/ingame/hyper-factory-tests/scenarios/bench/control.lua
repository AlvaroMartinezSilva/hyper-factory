-- UPS benchmark. --test-arg selects the case:
--   empty                     baseline map, nothing built
--   native:N                  N assembling-machine-2 (gears) fed and emptied by inserters and infinity chests
--   hyper:N:F                 F Hyper Factories that together simulate N of the same machines, each fed by the
--                             same inserter + infinity chest pair
-- Measurement: LuaProfiler over MEASURE ticks after WARMUP ticks; it covers the whole game update, not only Lua.
local WARMUP, MEASURE = 300, 1200
local HF = "hyper-factory"
local profiler
local function say(msg) log("HYPER_TEST " .. msg) end

local function parse()
  local arg = script.test_arg or "empty"
  local kind, a, b = arg:match("^(%a+):?(%d*):?(%d*)$")
  return kind or "empty", tonumber(a) or 0, tonumber(b) or 0
end

local function surface()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.always_day = true
  return s
end

local function generate(s, w, h)
  s.request_to_generate_chunks({ w / 2, h / 2 }, math.ceil(math.max(w, h) / 64) + 1)
  s.force_generate_chunk_requests()
end

local function power_grid(s, w, h)
  -- One test source per substation; substations every 18 tiles cover everything.
  for x = 0, w, 18 do
    for y = 0, h, 18 do
      s.create_entity({ name = "substation", position = { x + 0.0, y + 0.0 }, force = "player" })
      local src = s.create_entity({ name = "hyper-test-source", position = { x + 2, y + 0 }, force = "player" })
      if src then storage.sources[#storage.sources + 1] = src end
    end
  end
end

local function infinity(s, pos, item, remove)
  local c = s.create_entity({ name = "infinity-chest", position = pos, force = "player" })
  if item then
    c.infinity_container_filters = { { index = 1, name = item, quality = "normal", count = 100, mode = "exactly" } }
    c.insert({ name = item, count = 100 })
  end
  c.remove_unfiltered_items = remove or false
  return c
end

local function inserter(s, from, to)
  -- Vanilla inserters ignore custom vectors: orient them so they pick up on the `from` side (always west here).
  local i = s.create_entity({ name = "fast-inserter", position = { (from[1] + to[1]) / 2, (from[2] + to[2]) / 2 },
    direction = defines.direction.east, force = "player" })
  if i.pickup_position.x > i.position.x then i.direction = defines.direction.west end
  assert(i.pickup_position.x < i.position.x and i.drop_position.x > i.position.x, "inserter orientation")
  return i
end

-- Cell 6 wide x 4 tall: plate chest -> inserter -> machine -> inserter -> voiding chest. Avoid substation rows.
local function cell_positions(n)
  local cols = math.ceil(math.sqrt(n))
  local out = {}
  for i = 0, n - 1 do
    local cx, cy = i % cols, math.floor(i / cols)
    out[#out + 1] = { 4 + cx * 7, 4 + cy * 5 }
  end
  return out, cols * 7 + 8, math.ceil(n / cols) * 5 + 8
end

local function build_native(n)
  local s = surface()
  local cells, w, h = cell_positions(n)
  generate(s, w, h)
  power_grid(s, w, h)
  game.forces.player.recipes["iron-gear-wheel"].enabled = true
  for _, p in ipairs(cells) do
    local x, y = p[1], p[2]
    local m = s.create_entity({ name = "assembling-machine-2", position = { x + 2.5, y + 1.5 }, force = "player" })
    if m then
      m.set_recipe("iron-gear-wheel")
      infinity(s, { x - 0.5, y + 1.5 }, "iron-plate")
      inserter(s, { x - 0.5, y + 1.5 }, { x + 1.5, y + 1.5 })
      inserter(s, { x + 3.5, y + 1.5 }, { x + 5.5, y + 1.5 })
      infinity(s, { x + 5.5, y + 1.5 }, nil, true)
    end
  end
end

local function build_hyper(n, f)
  local s = surface()
  generate(s, 64, 64)
  game.forces.player.recipes["iron-gear-wheel"].enabled = true
  -- Compile one real machine, then scale its plan to n/f machines per factory.
  s.create_entity({ name = "substation", position = { 0, 0 }, force = "player" })
  local m = s.create_entity({ name = "assembling-machine-2", position = { 10.5, 10.5 }, force = "player" })
  m.set_recipe("iron-gear-wheel")
  local tags = assert(remote.call(HF, "compress_area", 1, { { 8, 8 }, { 13, 13 } }, "player"))
  local per = math.max(1, math.floor(n / f))
  local st = tags.plan.steps[1]
  st.speed, st.power, st.drain, st.count = st.speed * per, st.power * per, st.drain * per, per
  tags.plan.machine_count = per
  tags.plan.escrow = {}
  tags.contents = {}
  local cols = math.ceil(math.sqrt(f))
  local w, h = cols * 12 + 16, math.ceil(f / cols) * 9 + 16
  generate(s, w, h)
  power_grid(s, w, h)
  for i = 0, f - 1 do
    local x, y = 8 + (i % cols) * 12, 8 + math.floor(i / cols) * 9
    remote.call(HF, "place", 1, { x + 0.5, y + 0.5 }, "player", tags)
    -- feed the west input port at (x-2, y) and empty the east output port at (x+2, y)
    infinity(s, { x - 3.5, y + 0.5 }, "iron-plate")
    inserter(s, { x - 3.5, y + 0.5 }, { x - 1.5, y + 0.5 })
    -- second line, so the factory is not completely starved
    infinity(s, { x - 3.5, y - 0.5 }, "iron-plate")
    inserter(s, { x - 3.5, y - 0.5 }, { x - 1.5, y - 0.5 })
    inserter(s, { x + 2.5, y + 0.5 }, { x + 4.5, y + 0.5 })
    infinity(s, { x + 4.5, y + 0.5 }, nil, true)
  end
end

script.on_init(function()
  storage.sources = {}
  local kind, n, f = parse()
  if kind == "native" then build_native(n)
  elseif kind == "hyper" then build_hyper(n, f)
  end
  say("built " .. (script.test_arg or "empty") .. " entities=" .. #game.surfaces.nauvis.find_entities_filtered({ force = "player" }))
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick % 600 == 0 then for _, s in ipairs(storage.sources) do if s.valid then s.energy = 1e9 end end end
  if e.tick == WARMUP then
    profiler = helpers.create_profiler() -- not serializable, keep it out of storage
  elseif e.tick == WARMUP + MEASURE then
    profiler.stop()
    profiler.divide(MEASURE)
    log({ "", "HYPER_TEST BENCH " .. (script.test_arg or "empty") .. " per-tick ", profiler })
    local hyper = remote.call(HF, "count")
    local s = game.surfaces.nauvis
    local chest = s.find_entities_filtered({ name = "infinity-chest", limit = 1 })[1]
    if chest then say("sample infinity-chest items=" .. chest.get_inventory(defines.inventory.chest).get_item_count()
      .. " filters=" .. serpent.line(chest.infinity_container_filters)) end
    for _, t in ipairs({ "assembling-machine", "inserter", "electric-energy-interface", "linked-container" }) do
      local e = s.find_entities_filtered({ type = t, limit = 1, force = "player" })[1]
      if e then
        local st = e.status
        for k, v in pairs(defines.entity_status) do if v == st then st = k end end
        say("sample " .. e.name .. " status=" .. tostring(st) .. " energy=" .. tostring(e.energy)
          .. (t == "linked-container" and (" items=" .. e.get_inventory(defines.inventory.chest).get_item_count()) or ""))
      end
    end
    local gears = game.forces.player.get_item_production_statistics("nauvis").get_input_count("iron-gear-wheel")
    say("ASSERTIONS PASSED factories=" .. hyper .. " gears_made=" .. gears)
    script.finish_test(true)
  end
end)
