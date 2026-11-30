local function inspect(label)
  for _, name in ipairs({"hyper-plain", "hyper-productivity"}) do
    local force = game.forces[name]; local lab = storage[name]
    local inventory = lab.get_inventory(defines.inventory.lab_input)
    log("HYPER_LAB " .. label .. " tick=" .. game.tick .. " force=" .. name .. " tech=" .. (force.current_research and force.current_research.name or "none") .. " progress=" .. force.research_progress .. " science=" .. inventory.get_item_count("automation-science-pack"))
  end
end
script.on_init(function()
  local surface = game.surfaces[1]; surface.request_to_generate_chunks({0,0},1); surface.force_generate_chunk_requests()
  for i,name in ipairs({"hyper-plain", "hyper-productivity"}) do
    local force=game.create_force(name)
    local lab=assert(surface.create_entity{name="lab", position={i*5,0}, force=force})
    storage[name]=lab
    assert(lab.get_inventory(defines.inventory.lab_input).insert{name="automation-science-pack",count=2}==2)
    if i==2 then assert(lab.get_module_inventory().insert{name="productivity-module-3",count=2}==2) end
    assert(force.add_research("hyper-poc-a"))
  end
  inspect("initial")
end)
script.on_event(defines.events.on_tick,function(event)
  for _, name in ipairs({"hyper-plain", "hyper-productivity"}) do storage[name].energy=1000000 end
  if event.tick==60 or event.tick==120 or event.tick==300 then inspect("observe") end
  if event.tick==300 then
    assert(math.abs(game.forces["hyper-plain"].research_progress - 0.2) < 0.0001)
    assert(math.abs(game.forces["hyper-productivity"].research_progress - 0.24) < 0.0001)
    for _, name in ipairs({"hyper-plain", "hyper-productivity"}) do local f=game.forces[name]; f.cancel_current_research(); assert(f.add_research("hyper-poc-b")) end
    inspect("switched")
  end
  if event.tick==360 or event.tick==420 then inspect("after-switch") end
  if event.tick==420 then
    for _, name in ipairs({"hyper-plain", "hyper-productivity"}) do assert(storage[name].get_inventory(defines.inventory.lab_input).insert{name="automation-science-pack",count=2}==2) end
    inspect("refilled")
  end
  if event.tick==480 or event.tick==600 then inspect("after-refill") end
  if event.tick==600 then
    assert(math.abs(game.forces["hyper-plain"].research_progress - 0.2) < 0.0001)
    assert(math.abs(game.forces["hyper-productivity"].research_progress - 0.24) < 0.0001)
    for _, name in ipairs({"hyper-plain", "hyper-productivity"}) do local f=game.forces[name]; f.cancel_current_research(); assert(f.add_research("hyper-poc-a")) end
    inspect("returned-to-a")
    assert(math.abs(game.forces["hyper-plain"].research_progress - 0.2) < 0.0001)
    assert(math.abs(game.forces["hyper-productivity"].research_progress - 0.24) < 0.0001)
    script.finish_test(true)
  end
end)
