local function inspect(label)
  for _, name in ipairs({"plain","numal"}) do
    local e=storage[name]
    log("HF_PY_MODULES "..label.." tick="..game.tick.." machine="..name.." progress="..e.crafting_progress.." speed="..e.crafting_speed.." status="..e.status)
  end
end
script.on_init(function()
  local s=game.surfaces[1]; s.request_to_generate_chunks({0,0},3); s.force_generate_chunk_requests()
  local force=game.forces.player
  assert(force.recipes["numal-mk02"], "missing numal-mk02 recipe")
  force.recipes["numal-mk02"].enabled=true
  for i,name in ipairs({"plain","numal"}) do
    local e=assert(s.create_entity{name="rc-mk01",position={i*30,0},force=force});storage[name]=e
    assert(e.set_recipe("numal-mk02"),"set recipe failed")
    local inv=e.get_inventory(defines.inventory.crafter_input)
    for item,count in pairs({numal=2,["caged-mukmoux"]=1,guts=5,bedding=10,["water-barrel"]=15}) do
      local inserted=inv.insert{name=item,count=count}; assert(inserted==count,"failed ingredient "..item.." inserted="..inserted)
    end
    if name=="numal" then
      local modules=e.get_module_inventory()
      log("HF_PY_MODULES allowed numal="..tostring(modules.can_insert{name="numal",count=1}).." speed-module="..tostring(modules.can_insert{name="speed-module",count=1}))
      local bad=modules.insert{name="speed-module",count=1}
      log("HF_PY_MODULES speed-module actual_insert="..bad)
      assert(bad==0,"forbidden speed module accepted")
      assert(modules.insert{name="numal",count=1}==1,"allowed numal rejected")
    end
  end
  inspect("initial")
end)
script.on_event(defines.events.on_tick,function(event)
  for _,name in ipairs({"plain","numal"}) do storage[name].energy=100000000 end
  if event.tick==60 or event.tick==120 or event.tick==300 then inspect("observe") end
  if event.tick==300 then
    assert(storage.numal.crafting_progress > storage.plain.crafting_progress * 10,"numal did not accelerate recipe")
  end
  if event.tick==3700 then
    local out=storage.numal.get_inventory(defines.inventory.crafter_output)
    local barrels=out.get_item_count("barrel"); local cages=out.get_item_count("cage"); local upgraded=out.get_item_count("numal-mk02")
    log("HF_PY_MODULES result tick="..event.tick.." barrel="..barrels.." cage="..cages.." numal-mk02="..upgraded)
    assert(barrels==15,"expected returned barrels"); assert(cages==1,"expected returned cage")
    script.finish_test(true)
  end
end)
