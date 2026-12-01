-- Fluid chain: sulfur (water + petroleum gas -> sulfur) feeding sulfuric acid (sulfur + iron + water -> acid).
-- Two fluid inputs from real infinity pipes, one item input, one internal item, one fluid output into a pipe.
-- Checks: port layout and pipe connections, exact fluid and item ledgers, output back-pressure.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function near(a, b, msg) check(math.abs(a - b) <= 1e-3 * math.max(1, math.abs(b)), msg .. ": " .. a .. " vs " .. b) end
local END = 1800

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  local force = game.forces.player
  for _, r in ipairs({ "sulfur", "sulfuric-acid" }) do force.recipes[r].enabled = true end

  -- Source machines: 2 sulfur plants and 1 acid plant (acid is sulfur-limited, so sulfur never piles up).
  local machines = {}
  for i, r in ipairs({ "sulfur", "sulfur", "sulfuric-acid" }) do
    local m = assert(s.create_entity({ name = "chemical-plant", position = { -20 + i * 4, 0 }, force = "player" }))
    m.set_recipe(r)
    machines[#machines + 1] = m
  end
  local tags, errs = remote.call(HF, "compress_area", 1, { { -20, -3 }, { -6, 3 } }, "player")
  check(tags, "compress failed: " .. serpent.line(errs))

  local pos = { 20.5, 0.5 }
  storage.id = remote.call(HF, "place", 1, pos, "player", tags)
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e9

  local info = remote.call(HF, "info", storage.id)
  check(info.status ~= nil and not tostring(info.status):find("invalid"), "status " .. tostring(info.status))
  local fin, fout = info.fluid_in, info.fluid_out
  check(fin["water/fluid"] and fin["petroleum-gas/fluid"] and fout["sulfuric-acid/fluid"], "fluid ports " .. serpent.line({ fin, fout }))
  check(info.ports == 5, "2 item + 3 fluid ports in total, got " .. info.ports)

  -- One infinity pipe right outside each fluid input port, on the side the port opens to.
  local function outside(port)
    local d = { x = port.position.x - (pos[1]), y = port.position.y - (pos[2]) }
    return { port.position.x + (d.x > 1 and 1 or d.x < -1 and -1 or 0), port.position.y + (d.y > 1 and 1 or d.y < -1 and -1 or 0) }
  end
  for k, port in pairs(fin) do
    local name = k:match("^(.*)/")
    local pipe = assert(s.create_entity({ name = "infinity-pipe", position = outside(port), force = "player" }))
    pipe.set_infinity_pipe_filter({ name = name, percentage = 1, mode = "at-least" })
    local neighbours = port.get_fluid_box_neighbours(1)
    check(#neighbours >= 1, k .. " port is not connected to its pipe")
  end
  -- Output: a plain pipe holds what the factory delivers; when it is full the factory must hold the rest.
  local out = fout["sulfuric-acid/fluid"]
  storage.out_pipe = assert(s.create_entity({ name = "pipe", position = outside(out), force = "player" }))
  check(#out.get_fluid_box_neighbours(1) >= 1, "acid port is not connected to the pipe")
  storage.out = out
  check(info.input.get_inventory(defines.inventory.chest).insert({ name = "iron-plate", count = 100 }) == 100, "plates")
  storage.fed_plates = 100
  say("setup done, fluid ports in=" .. table_size(fin) .. " out=" .. table_size(fout))
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick ~= END then return end
  local info = remote.call(HF, "info", storage.id)
  local c, p = info.totals.consumed, info.totals.produced
  local acid_crafts = (c["iron-plate/normal"] or 0)
  local sulfur_made = p["sulfur/normal"] or 0
  local sulfur_crafts = sulfur_made / 2
  check(acid_crafts > 0 and sulfur_crafts > 0, "both steps must run, status " .. tostring(info.status))
  near(c["water/fluid"] or 0, 30 * sulfur_crafts + 100 * acid_crafts, "water per craft")
  near(c["petroleum-gas/fluid"] or 0, 30 * sulfur_crafts, "petroleum gas per craft")
  check((c["sulfur/normal"] or 0) == 5 * acid_crafts, "sulfur per acid craft")
  check(sulfur_made == (c["sulfur/normal"] or 0) + (info.pool["sulfur/normal"] or 0), "sulfur ledger")
  local made = p["sulfuric-acid/fluid"] or 0
  near(made, 50 * acid_crafts, "acid per craft")
  local delivered = storage.out.get_fluid_segment_fluid and storage.out.has_fluid_segment(1) and storage.out.get_fluid_segment_fluid(1)
  local in_pipes = delivered and delivered.amount or 0
  near(in_pipes + (info.pending["sulfuric-acid/fluid"] or 0), made, "acid ledger (pipes + waiting)")
  local plates_left = info.input.get_inventory(defines.inventory.chest).get_item_count("iron-plate")
  check(plates_left + acid_crafts == storage.fed_plates, "plate ledger")
  say(string.format("RESULT sulfur_crafts=%.0f acid_crafts=%d acid=%.1f in_pipes=%.1f waiting=%.1f status=%s",
    sulfur_crafts, acid_crafts, made, in_pipes, info.pending["sulfuric-acid/fluid"] or 0, tostring(info.status)))
  say("ASSERTIONS PASSED")
  script.finish_test(true)
end)
