-- End-to-end test: compress a real chain (3 assembling-machine-2, speed modules, gear -> belt) and compare it
-- with an identical native chain. Checks conservation, energy, no overproduction, ports with a real inserter,
-- and that unpack returns every machine and module.
local HF = "hyper-factory"
local TICKS = 1200
local log_prefix = "HYPER_TEST "
local function say(msg) log(log_prefix .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end

local function create(s, name, pos, extra)
  local spec = { name = name, position = pos, force = "player" }
  for k, v in pairs(extra or {}) do spec[k] = v end
  return assert(s.create_entity(spec), "could not create " .. name)
end

local function build_chain(s, x0)
  local g1 = create(s, "assembling-machine-2", { x0, 0 })
  local g2 = create(s, "assembling-machine-2", { x0, 4 })
  local b = create(s, "assembling-machine-2", { x0 + 4, 2 })
  assert(g1.set_recipe("iron-gear-wheel") and g2.set_recipe("iron-gear-wheel") and b.set_recipe("transport-belt"))
  for _, g in ipairs({ g1, g2 }) do
    assert(g.get_inventory(defines.inventory.crafter_modules).insert({ name = "speed-module", count = 1 }) == 1)
  end
  create(s, "substation", { x0 + 2, -3 })
  create(s, "hyper-test-source", { x0 + 4, -3 })
  return { g1, g2, b }
end

local function count_items(inv, name) return inv and inv.get_item_count(name) or 0 end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.request_to_generate_chunks({ 0, 0 }, 4); s.force_generate_chunk_requests()
  s.always_day = true
  local force = game.forces.player
  for _, r in pairs({ "iron-gear-wheel", "transport-belt" }) do force.recipes[r].enabled = true end
  storage.t = {}
  local t = storage.t

  -- Native reference chain at x=0.
  t.native = build_chain(s, 0)

  -- Chain to compress at x=40, then compressed into a factory at x=80.
  build_chain(s, 40)
  local area = { { 37, -3 }, { 47, 7 } }
  local plan, errors = remote.call(HF, "compile_area", 1, area, "player")
  check(plan, "compile failed: " .. serpent.line(errors))
  check(#plan.steps == 2, "expected 2 steps, got " .. #plan.steps)
  check(plan.machine_count == 3, "machine count")
  local escrow = {}
  for _, c in ipairs(plan.escrow) do escrow[c.name] = (escrow[c.name] or 0) + c.count end
  check(escrow["assembling-machine-2"] == 3 and escrow["speed-module"] == 2, "escrow " .. serpent.line(escrow))
  local tags, errs = remote.call(HF, "compress_area", 1, area, "player")
  check(tags, "compress failed: " .. serpent.line(errs))
  check(#s.find_entities_filtered({ area = area, type = "assembling-machine" }) == 0, "originals not removed")

  -- A fail-closed case: a furnace that never ran has no recipe.
  local furnace = create(s, "electric-furnace", { 40, 30 })
  local p2, e2 = remote.call(HF, "compile_area", 1, { { 38, 28 }, { 42, 32 } }, "player")
  check(p2 == nil and e2 and e2[1]:find("no active recipe"), "furnace without recipe must be rejected")
  furnace.destroy()

  t.id = remote.call(HF, "place", 1, { 80, 0 }, "player", tags)
  create(s, "substation", { 80, -5 })
  t.factory_source = create(s, "hyper-test-source", { 83, -5 })
  t.native_source = s.find_entities_filtered({ name = "hyper-test-source", position = { 4, -3 } })[1]
  -- Real inserters: chest -> inserter -> input port (west edge x=78), output port (east x=82) -> inserter -> chest.
  t.in_chest = create(s, "steel-chest", { 76, 0 })
  t.ins_in = create(s, "fast-inserter", { 77, 0 }, { direction = defines.direction.west })
  t.ins_out = create(s, "fast-inserter", { 83, 0 }, { direction = defines.direction.west })
  t.out_chest = create(s, "steel-chest", { 84, 0 })
  t.ins_in.pickup_position = { 76.5, 0.5 }; t.ins_in.drop_position = { 78.5, 0.5 }
  t.ins_out.pickup_position = { 82.5, 0.5 }; t.ins_out.drop_position = { 84.5, 0.5 }
  local info = remote.call(HF, "info", t.id)
  check(info.ports == 2, "expected the input and the output inventory, got " .. tostring(info.ports))
  t.input = info.input
  t.output = info.output
  t.fed_native, t.fed_factory = 0, 0
  t.native_source.energy, t.factory_source.energy = 1e9, 1e9
  t.native_energy0 = 1e9
  say("setup done, max power " .. info.max_power * 60 / 1e3 .. " kW")
end)

local function feed_native(t)
  -- Keep each native gear maker supplied with plates and move gears to the belt maker (script hands).
  local g1, g2, b = t.native[1], t.native[2], t.native[3]
  for _, g in ipairs({ g1, g2 }) do
    local inv = g.get_inventory(defines.inventory.crafter_input)
    local have = count_items(inv, "iron-plate")
    if have < 20 then local n = inv.insert({ name = "iron-plate", count = 20 - have }); t.fed_native = t.fed_native + n end
    local out = g.get_inventory(defines.inventory.crafter_output)
    local gears = count_items(out, "iron-gear-wheel")
    if gears > 0 then
      local bin = b.get_inventory(defines.inventory.crafter_input)
      local n = bin.insert({ name = "iron-gear-wheel", count = gears })
      if n > 0 then out.remove({ name = "iron-gear-wheel", count = n }) end
    end
  end
  local bin = b.get_inventory(defines.inventory.crafter_input)
  local plates = count_items(bin, "iron-plate")
  if plates < 20 then local n = bin.insert({ name = "iron-plate", count = 20 - plates }); t.fed_native = t.fed_native + n end
end

local function feed_factory(t)
  local inv = t.in_chest.get_inventory(defines.inventory.chest)
  local have = count_items(inv, "iron-plate")
  if have < 200 then local n = inv.insert({ name = "iron-plate", count = 200 - have }); t.fed_factory = t.fed_factory + n end
  -- One inserter cannot carry 4.5 plates/s; top the port up directly, as the native chain is fed by script.
  local port = t.input.get_inventory(defines.inventory.chest)
  local p = count_items(port, "iron-plate")
  if p < 100 then local n = port.insert({ name = "iron-plate", count = 100 - p }); t.fed_factory = t.fed_factory + n end
end

script.on_event(defines.events.on_tick, function(e)
  local t = storage.t
  if not t then return end
  feed_native(t)
  feed_factory(t)
  if e.tick == TICKS then
    local info = remote.call(HF, "info", t.id)
    local produced = info.totals.produced
    local belts_made = produced["transport-belt/normal"] or 0
    local gears_made = produced["iron-gear-wheel/normal"] or 0
    local plates_used = info.totals.consumed["iron-plate/normal"] or 0
    local gears_used = info.totals.consumed["iron-gear-wheel/normal"] or 0
    local out_inv = t.output.get_inventory(defines.inventory.chest)
    local in_inv = t.input.get_inventory(defines.inventory.chest)
    local chest_out = count_items(t.out_chest.get_inventory(defines.inventory.chest), "transport-belt")
    local belts_seen = count_items(out_inv, "transport-belt") + chest_out + (info.pending["transport-belt/normal"] or 0)
    local plates_left = count_items(in_inv, "iron-plate") + count_items(t.in_chest.get_inventory(defines.inventory.chest), "iron-plate")
    local native_belts = t.native[3].products_finished * 2
    local function held(ins, name)
      local h = ins.held_stack
      return (h and h.valid_for_read and h.name == name) and h.count or 0
    end
    belts_seen = belts_seen + held(t.ins_out, "transport-belt")
    plates_left = plates_left + held(t.ins_in, "iron-plate")
    local factory_energy = 1e9 - t.factory_source.energy
    local native_energy = 1e9 - t.native_source.energy
    say(string.format("native belts=%d factory belts=%d gears=%d/%d plates=%d energy native=%.0f factory=%.0f status=%s",
      native_belts, belts_made, gears_made, gears_used, plates_used, native_energy, factory_energy, tostring(info.status)))
    -- Conservation inside the factory.
    check(plates_used == 2 * gears_made + belts_made / 2, "plate ledger " .. plates_used .. " vs " .. (2 * gears_made + belts_made / 2))
    check(gears_used == belts_made / 2, "gear ledger")
    check((info.pool["iron-gear-wheel/normal"] or 0) == gears_made - gears_used, "gear pool")
    check(belts_seen == belts_made, "belts lost or duplicated: seen " .. belts_seen .. " made " .. belts_made)
    check(t.fed_factory == plates_used + plates_left, "plates lost: fed " .. t.fed_factory .. " used " .. plates_used .. " left " .. plates_left)
    check(chest_out > 0, "output inserter moved nothing")
    -- Production close to native and never above it (plus one update of granularity).
    check(belts_made <= native_belts + 4, "factory overproduced: " .. belts_made .. " > " .. native_belts)
    check(belts_made >= native_belts * 0.75, "factory underproduced: " .. belts_made .. " < " .. native_belts)
    check(factory_energy > 0, "no energy charged")
    say("RESULT native_belts=" .. native_belts .. " factory_belts=" .. belts_made .. " native_J=" .. native_energy .. " factory_J=" .. factory_energy)

    -- Unpack returns machines and modules to the ground.
    local s = game.surfaces.nauvis
    check(remote.call(HF, "unpack", t.id), "unpack failed")
    local ground = {}
    for _, it in pairs(s.find_entities_filtered({ area = { { 70, -10 }, { 90, 10 } }, name = "item-on-ground" })) do
      ground[it.stack.name] = (ground[it.stack.name] or 0) + it.stack.count
    end
    check(ground["assembling-machine-2"] == 3, "machines not returned: " .. serpent.line(ground))
    check(ground["speed-module"] == 2, "modules not returned")
    check(ground["hyper-factory"] == 1, "frame not returned: " .. serpent.line(ground))
    check(remote.call(HF, "count") == 0, "factory not forgotten")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
