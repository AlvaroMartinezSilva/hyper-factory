-- Blueprints carry the plan but not the machines: a factory built from a blueprint ghost must wait for its
-- machines in the input port, take them into escrow, and only then produce.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  game.forces.player.recipes["iron-gear-wheel"].enabled = true
  local m = assert(s.create_entity({ name = "assembling-machine-2", position = { 0.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  local tags = assert(remote.call(HF, "compress_area", 1, { { -2, -2 }, { 3, 3 } }, "player"))
  local original = remote.call(HF, "place", 1, { 10.5, 0.5 }, "player", tags)
  local bp = remote.call(HF, "blueprint_tags", original)
  check(bp and bp.plan and bp.needs and not bp.escrow and not bp.plan.contents, "blueprint tags: plan + needs only")
  check(bp.needs[1].name == "assembling-machine-2" and bp.needs[1].count == 1, "needs the machine: " .. serpent.line(bp.needs))
  storage.bp = bp
end)

local function build_from_ghost()
  local s = game.surfaces.nauvis
  local bp = storage.bp
  -- Build from a ghost carrying the blueprint tags, as robots or players would (after the mod's on_init).
  local ghost = assert(s.create_entity({ name = "entity-ghost", inner_name = "hyper-factory", position = { 30.5, 0.5 }, force = "player", tags = bp }))
  local _, built = ghost.revive({ raise_revive = true })
  check(built and built.valid, "ghost revived")
  storage.id = built.unit_number
  s.create_entity({ name = "substation", position = { 30, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 33, 6 }, force = "player" })
  storage.src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  check(info, "factory registered from the ghost (count " .. remote.call(HF, "count") .. ")")
  storage.input = info.input
  storage.input.get_inventory(defines.inventory.chest).insert({ name = "iron-plate", count = 100 })
end

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 1 then build_from_ghost() return end
  local inv = storage.input and storage.input.get_inventory(defines.inventory.chest)
  if e.tick == 300 then
    local info = remote.call(HF, "info", storage.id)
    check(tostring(info.status):find("needs machines"), "must wait for machines, status " .. tostring(info.status))
    check((info.totals.produced["iron-gear-wheel/normal"] or 0) == 0, "no production without machines")
    say("waiting: " .. info.status)
    inv.insert({ name = "assembling-machine-2", count = 1 })
  elseif e.tick == 1500 then
    local info = remote.call(HF, "info", storage.id)
    local gears = info.totals.produced["iron-gear-wheel/normal"] or 0
    check(gears > 0, "produces after the machine arrives, status " .. tostring(info.status))
    check(inv.get_item_count("assembling-machine-2") == 0, "machine taken from the port")
    check(info.escrow[1] and info.escrow[1].name == "assembling-machine-2", "machine in escrow: " .. serpent.line(info.escrow))
    check(info.needs == nil, "nothing more needed")
    say(string.format("RESULT gears=%d status=%s", gears, tostring(info.status)))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
