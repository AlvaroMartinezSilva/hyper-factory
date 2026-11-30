local function state(force, machine, surface)
 local selected=remote.call("pywiki_turd_page","get_turd_selection",force.index,"fawogae-upgrade")
 local compost=remote.call("pywiki_turd_page","get_turd_selection",force.index,"compost-upgrade")
 local beacons=surface.find_entities_filtered{name="hidden-beacon-turd",force=force}
 local module="none"
 if #beacons>0 then
  local inv=beacons[1].get_module_inventory()
  if inv and inv[1] and inv[1].valid_for_read then module=inv[1].name end
 end
 return string.format("selection=%s compost=%s old=%s new=%s recipe=%s beacon=%d module=%s",tostring(selected),tostring(compost),tostring(force.recipes["fawogae-1"].enabled),tostring(force.recipes["fawogae-1-nitrogen"].enabled),machine.get_recipe().name,#beacons,module)
end
local function setup()
 local player=game.get_player(1); assert(player and player.valid,"player missing")
 local force=player.force; local surface=player.surface
 local machine=surface.create_entity{name="fawogae-plantation-mk01",position={x=15,y=15},force=force}
 local compost=surface.create_entity{name="compost-plant-mk01",position={x=40,y=40},force=force}
 assert(machine and compost,"entity creation failed")
 force.recipes["fawogae-1"].enabled=true; machine.set_recipe("fawogae-1")
 assert(machine.get_recipe() and machine.get_recipe().name=="fawogae-1","recipe not set")
 force.technologies["fawogae-upgrade"].researched=true
 force.technologies["compost-upgrade"].researched=true
 storage.machine=machine
 storage.before=state(force,machine,surface)
 remote.call("pywiki_turd_page","new_turd",{skip_gui=true,player_index=player.index,master_tech_name="fawogae-upgrade",sub_tech_name="n2-ferti"})
 remote.call("pywiki_turd_page","new_turd",{skip_gui=true,player_index=player.index,master_tech_name="compost-upgrade",sub_tech_name="constant"})
 storage.after=state(force,machine,surface)
 log("HF_PERSIST before "..storage.before)
 log("HF_PERSIST after "..storage.after)
 assert(storage.before~=storage.after,"fingerprint did not change")
 assert(machine.get_recipe().name=="fawogae-1-nitrogen","recipe not replaced")
 assert(string.find(storage.after,"beacon=1 module=",1,true) and not string.find(storage.after,"module=none",1,true),"upgrade beacon missing module")
 game.auto_save("hf-turd-persistence")
end
local function verify()
 local player=game.get_player(1); assert(player and player.valid,"player missing")
 assert(storage.machine and storage.machine.valid,"saved machine reference invalid")
 local after=state(player.force,storage.machine,player.surface)
 log("HF_PERSIST saved "..tostring(storage.after))
 log("HF_PERSIST loaded "..after)
 local invalidation=after~=storage.before
 log("HF_PERSIST cache_needs_invalidation="..tostring(invalidation))
 assert(after==storage.after and invalidation,"state did not persist or stale fingerprint undetected")
 assert(remote.call("pywiki_turd_page","get_turd_selection",player.force.index,"compost-upgrade")=="constant","compost selection lost")
end
script.on_event(defines.events.on_tick,function(event)
 if script.test_arg=="setup" then
  if event.tick==2 then
   local ok,err=pcall(setup); if not ok then log("HF_PERSIST ERROR "..tostring(err)); script.finish_test(false) end
  elseif event.tick==120 then script.finish_test(true) end
 elseif script.test_arg=="verify" then
  local ok,err=pcall(verify); if not ok then log("HF_PERSIST ERROR "..tostring(err)) end
  script.finish_test(ok)
 end
end)
