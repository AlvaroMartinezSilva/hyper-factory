-- Output multiplier, several points in one run:
--   1. x1: one assembling machine 2 making gears, rate measured;
--   2. set x3 without the machines: keeps running at x1 and says what it needs;
--   3. the two machines arrive in the input port: runs at x3, three times the rate and power;
--   4. set x2: the surplus machine comes out of the output port, runs at x2;
--   5. blueprint tags ask for two copies of the machines; invalid multipliers are refused;
--   6. circuit wires: the input and output ports send their contents to a wired combinator.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local GEAR = "iron-gear-wheel/normal"
local WINDOW = 600

local function info() return remote.call(HF, "info", storage.id) end
local function gears() return info().totals.produced[GEAR] or 0 end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  game.forces.player.recipes["iron-gear-wheel"].enabled = true
  local m = assert(s.create_entity({ name = "assembling-machine-2", position = { 0.5, 0.5 }, force = "player" }))
  m.set_recipe("iron-gear-wheel")
  local tags = assert(remote.call(HF, "compress_area", 1, { { -2, -2 }, { 3, 3 } }, "player"))
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", tags)
  s.create_entity({ name = "substation", position = { 20, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 23, 6 }, force = "player" })
  local i = info()
  storage.input = i.input.get_inventory(defines.inventory.chest)
  storage.output = i.output.get_inventory(defines.inventory.chest)
  storage.power1 = i.max_power
  check(i.multiplier == 1 and i.target == 1, "starts at x1")
  -- 6. Wire each item port to a constant combinator so their circuit networks exist.
  storage.nets = {}
  for name, port in pairs({ input = i.input, output = i.output }) do
    local cc = assert(s.create_entity({ name = "constant-combinator", position = { port.position.x, port.position.y - 3 }, force = "player" }))
    local a = port.get_wire_connector(defines.wire_connector_id.circuit_red, true)
    local b = cc.get_wire_connector(defines.wire_connector_id.circuit_red, true)
    check(a.connect_to(b, false), name .. " port takes a red wire")
    storage.nets[name] = port
  end
end)

local marks = {}
script.on_event(defines.events.on_tick, function(e)
  storage.src.energy = 1e10
  -- Plenty of plates, and gears never block the output.
  if storage.input.get_item_count("iron-plate") < 200 then storage.input.insert({ name = "iron-plate", count = 400 }) end
  storage.output.remove({ name = "iron-gear-wheel", count = 1000 })
  local t = e.tick
  if t == 60 then
    local net = storage.nets.input.get_circuit_network(defines.wire_connector_id.circuit_red)
    local plates = net and net.get_signal({ type = "item", name = "iron-plate" }) or 0
    say("RESULT circuit input iron-plate=" .. plates .. " (port holds " .. storage.input.get_item_count("iron-plate") .. ")")
    check(plates > 0, "input port sends its contents")
    storage.output.insert({ name = "copper-plate", count = 7 })
  elseif t == 62 then
    local net = storage.nets.output.get_circuit_network(defines.wire_connector_id.circuit_red)
    local copper = net and net.get_signal({ type = "item", name = "copper-plate" }) or 0
    say("RESULT circuit output copper-plate=" .. copper)
    check(copper == 7, "output port sends its contents")
    storage.output.remove({ name = "copper-plate", count = 7 })
  end
  if t == 120 then marks.a = gears()
  elseif t == 120 + WINDOW then
    marks.r1 = gears() - marks.a
    -- 2. Ask for x3 without the machines.
    local ok, err = remote.call(HF, "set_multiplier", storage.id, 0)
    check(not ok and err, "x0 refused")
    check(remote.call(HF, "set_multiplier", storage.id, 3), "x3 accepted")
    local i = info()
    say(string.format("RESULT x1 gears=%d status=%s", marks.r1, tostring(i.status)))
    check(i.multiplier == 1 and i.target == 3, "still x1 while machines are missing")
    check(i.needs and i.needs[1]:find("2x %[item=assembling%-machine%-2%]"), "needs 2 machines: " .. serpent.line(i.needs))
    marks.b = gears()
  elseif t == 120 + 2 * WINDOW then
    local r = gears() - marks.b
    check(math.abs(r - marks.r1) <= 2, "runs at x1 while waiting: " .. r .. " vs " .. marks.r1)
    -- 3. Deliver the machines.
    storage.input.insert({ name = "assembling-machine-2", count = 2 })
  elseif t == 240 + 2 * WINDOW then
    local i = info()
    check(i.multiplier == 3 and not i.needs, "x3 after delivery, status " .. tostring(i.status))
    check(storage.input.get_item_count("assembling-machine-2") == 0, "machines taken")
    check(math.abs(i.max_power - 3 * storage.power1) < 1e-6 * storage.power1, "power x3")
    marks.c = gears()
  elseif t == 240 + 3 * WINDOW then
    marks.r3 = gears() - marks.c
    say(string.format("RESULT x3 gears=%d (x1 %d, ratio %.3f)", marks.r3, marks.r1, marks.r3 / marks.r1))
    check(math.abs(marks.r3 - 3 * marks.r1) <= 3, "three times the rate")
    -- 4. Down to x2: the surplus machine comes back.
    check(remote.call(HF, "set_multiplier", storage.id, 2), "x2 accepted")
    local i = info()
    check(i.multiplier == 2, "runs at x2")
    check(storage.output.get_item_count("assembling-machine-2") == 1, "surplus machine in the output port")
    local held = 0
    for _, c in ipairs(i.escrow) do if c.name == "assembling-machine-2" then held = held + c.count end end
    check(held == 2, "escrow holds 2 machines, got " .. held)
    -- 5. Blueprints ask for two copies.
    local bp = remote.call(HF, "blueprint_tags", storage.id)
    check(bp.target == 2 and bp.needs[1].count == 2, "blueprint asks for x2: " .. serpent.line(bp.needs))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
