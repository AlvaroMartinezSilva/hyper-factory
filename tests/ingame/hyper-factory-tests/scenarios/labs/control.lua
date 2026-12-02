-- Research inside a factory: two labs (a hand-made line with the cost of "automation": 10 s a unit, one automation
-- pack) are fed packs and powered. While the force researches automation the factory consumes packs and advances the
-- research; while it researches something with another cost the labs keep their packs.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info() return remote.call(HF, "info", storage.id) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
  local ok, err = remote.call(HF, "add_lines", storage.id, { { machine = "lab", research = "automation", count = 2 } })
  check(ok, "lab line added: " .. tostring(err))
  s.create_entity({ name = "substation", position = { 26, 6 }, force = "player" })
  storage.src = s.create_entity({ name = "hyper-test-source", position = { 29, 6 }, force = "player" })
  storage.src.energy = 1e10
  local inv = info().input.get_inventory(defines.inventory.chest)
  inv.insert({ name = "lab", count = 2 })
  inv.insert({ name = "automation-science-pack", count = 40 })
  local force = game.forces.player
  force.technologies["automation"].researched = false
  force.technologies["logistic-science-pack"].researched = false
  -- First a technology with another cost: nothing happens.
  force.technologies["automation-science-pack"].researched = true   -- the prerequisite of both
  check(force.add_research("logistic-science-pack"), "logistic-science-pack can be researched")
end)

local function packs()
  return info().input.get_inventory(defines.inventory.chest).get_item_count("automation-science-pack")
end

script.on_event(defines.events.on_tick, function(e)
  local force = game.forces.player
  if e.tick % 300 == 0 then storage.src.energy = 1e10 end
  if e.tick == 400 then
    local st = info().plan.steps[1]
    check(st and st.lab and st.count == 2, "a lab step with 2 labs: " .. serpent.line(st))
    check(force.research_progress == 0 and packs() == 40, "another research: no progress, packs kept: " .. force.research_progress .. " " .. packs())
    check(force.current_research and info().status == "no matching research", "status says so: " .. tostring(info().status))
    force.cancel_current_research()
    check(force.add_research("automation"), "automation can be researched")
    check(force.current_research and force.current_research.name == "automation", "automation is being researched")
    say("switched to automation")
  elseif e.tick == 1600 then
    local used = 40 - packs()
    check(used >= 3, "packs used: " .. used)
    check(force.research_progress > 0.1 or force.technologies["automation"].researched, "automation advanced: " .. force.research_progress)
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
