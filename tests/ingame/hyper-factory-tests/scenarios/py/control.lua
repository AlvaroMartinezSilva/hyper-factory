-- Pyanodons compile test: a module-required machine (rc-mk01 running numal-mk02) must be rejected without its
-- creature module and accepted with it, taking the real module speed and keeping the module in escrow.
-- Also runs the compressed factory and checks the productivity-excluded, probabilistic recipe conserves inputs.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.request_to_generate_chunks({ 0, 0 }, 4); s.force_generate_chunk_requests()
  local force = game.forces.player
  force.recipes["numal-mk02"].enabled = true
  for _, e in pairs(s.find_entities_filtered({ area = { { -30, -30 }, { 30, 30 } }, type = { "tree", "simple-entity", "cliff", "fish" } })) do e.destroy() end

  local rc = assert(s.create_entity({ name = "rc-mk01", position = { 0, 0 }, force = "player" }))
  assert(rc.set_recipe("numal-mk02"))
  local box = rc.prototype.selection_box
  local area = { { box.left_top.x - 0.5, box.left_top.y - 0.5 }, { box.right_bottom.x + 0.5, box.right_bottom.y + 0.5 } }

  local plan, errors = remote.call(HF, "compile_area", 1, area, "player")
  check(plan == nil and errors and errors[1]:find("effectively stopped"), "module-less rc-mk01 must be rejected: " .. serpent.line(errors))
  say("rejected without module: " .. errors[1])

  local mods = rc.get_inventory(defines.inventory.crafter_modules)
  check(mods.insert({ name = "numal", count = 1 }) == 1, "numal module not accepted")
  local speed = rc.crafting_speed
  plan, errors = remote.call(HF, "compile_area", 1, area, "player")
  check(plan, "rc-mk01 with numal must compile: " .. serpent.line(errors))
  check(#plan.steps == 1 and plan.steps[1].recipe == "numal-mk02", "step")
  check(math.abs(plan.steps[1].speed - speed) < 1e-9, "speed must come from the live machine: " .. plan.steps[1].speed .. " vs " .. speed)
  local escrow = {}
  for _, c in ipairs(plan.escrow) do escrow[c.name] = (escrow[c.name] or 0) + c.count end
  check(escrow["rc-mk01"] == 1 and escrow["numal"] == 1, "escrow " .. serpent.line(escrow))
  say(string.format("accepted with module: speed %.4f, escrow %s", speed, serpent.line(escrow)))

  -- Py breeding recipes are long: check after two full crafts plus slack instead of a fixed time.
  local seconds = prototypes.recipe["numal-mk02"].energy / speed
  storage.check_tick = math.ceil(seconds * 60 * 2.2) + 600
  say(string.format("numal-mk02 takes %.1f s per craft at speed %.2f; checking at tick %d", seconds, speed, storage.check_tick))

  local tags = assert(remote.call(HF, "compress_area", 1, area, "player"))
  storage.id = remote.call(HF, "place", 1, { 20, 0 }, "player", tags)
  assert(s.create_entity({ name = "substation", position = { 20, -5 }, force = "player" }))
  storage.src = assert(s.create_entity({ name = "hyper-test-source", position = { 23, -5 }, force = "player" }))
  storage.src.energy = 1e9
  local info = remote.call(HF, "info", storage.id)
  storage.input = info.input
  storage.output = info.output
  local inv = info.input.get_inventory(defines.inventory.chest)
  storage.fed = {}
  for name, n in pairs({ ["water-barrel"] = 150, bedding = 100, guts = 50, ["caged-mukmoux"] = 10, numal = 20 }) do
    storage.fed[name] = inv.insert({ name = name, count = n })
  end
end)

script.on_event(defines.events.on_tick, function(e)
  if e.tick ~= storage.check_tick then return end
  local info = remote.call(HF, "info", storage.id)
  local crafts = 0
  local consumed = info.totals.consumed
  crafts = (consumed["caged-mukmoux/normal"] or 0)
  local inv_in = storage.input.get_inventory(defines.inventory.chest)
  local inv_out = storage.output.get_inventory(defines.inventory.chest)
  -- Every input is either still in the port or consumed by whole crafts.
  for name, fed in pairs(storage.fed) do
    local k = name .. "/normal"
    local left = inv_in.get_item_count(name)
    -- fed + made inside = still in port + consumed + held in the internal buffer (numal is both input and output)
    local made = info.totals.produced[k] or 0
    check(fed + made == left + (consumed[k] or 0) + (info.pool[k] or 0),
      name .. " ledger: fed " .. fed .. " made " .. made .. " left " .. left .. " consumed " .. (consumed[k] or 0) .. " pool " .. (info.pool[k] or 0))
  end
  local per = { ["water-barrel"] = 15, bedding = 10, guts = 5, ["caged-mukmoux"] = 1, numal = 2 }
  for name, n in pairs(per) do check((consumed[name .. "/normal"] or 0) == crafts * n, name .. " not consumed per craft") end
  local produced = info.totals.produced
  check((produced["barrel/normal"] or 0) == crafts * 15, "barrels returned per craft")
  check((produced["cage/normal"] or 0) == crafts, "cages returned per craft")
  local numal_out = produced["numal/normal"] or 0
  check(numal_out <= crafts and numal_out >= math.floor(crafts * 0.5), "returned numal is 50% and never productivity-boosted")
  local out_total = 0
  for k, n in pairs(produced) do
    local name = k:match("^(.*)/")
    out_total = out_total + n
    check(inv_out.get_item_count(name) + (info.pending[k] or 0) + (info.pool[k] or 0) == n or k == "numal/normal", "output ledger " .. k)
  end
  check(crafts > 0, "no crafts after two craft durations, status " .. tostring(info.status))
  say(string.format("RESULT crafts=%d barrels=%d cages=%d numal_returned=%d mk02=%d status=%s", crafts,
    produced["barrel/normal"] or 0, produced["cage/normal"] or 0, numal_out, produced["numal-mk02/normal"] or 0, tostring(info.status)))
  say("ASSERTIONS PASSED")
  script.finish_test(true)
end)
