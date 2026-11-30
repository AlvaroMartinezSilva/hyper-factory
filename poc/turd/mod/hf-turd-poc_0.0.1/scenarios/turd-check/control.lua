local function run()
 local player=game.get_player(1)
 assert(player and player.valid,"test player not available")
 local force=player.force
 local surface=player.surface
 local machine=surface.create_entity{name="fawogae-plantation-mk01",position={x=15,y=15},force=force}
 assert(machine and machine.valid,"fawogae machine creation failed")
 force.recipes["fawogae-1"].enabled=true
 machine.set_recipe("fawogae-1")
 assert(machine.get_recipe() and machine.get_recipe().name=="fawogae-1","initial recipe unavailable")
 force.technologies["fawogae-upgrade"].researched=true
 local old=force.recipes["fawogae-1"].enabled
 local new=force.recipes["fawogae-1-nitrogen"].enabled
 log(string.format("HF_TURD before old=%s new=%s recipe=%s",tostring(old),tostring(new),machine.get_recipe().name))
 remote.call("pywiki_turd_page","new_turd",{skip_gui=true,player_index=player.index,master_tech_name="fawogae-upgrade",sub_tech_name="n2-ferti"})
 local selection=remote.call("pywiki_turd_page","get_turd_selection",force.index,"fawogae-upgrade")
 log(string.format("HF_TURD after old=%s new=%s recipe=%s selection=%s",tostring(force.recipes["fawogae-1"].enabled),tostring(force.recipes["fawogae-1-nitrogen"].enabled),machine.get_recipe().name,tostring(selection)))
 assert(old and not new and not force.recipes["fawogae-1"].enabled and force.recipes["fawogae-1-nitrogen"].enabled,"recipe state did not change")
 assert(machine.get_recipe().name=="fawogae-1-nitrogen" and selection=="n2-ferti","active recipe or selection mismatch")
 local compost=surface.create_entity{name="compost-plant-mk01",position={x=40,y=40},force=force}
 assert(compost and compost.valid,"compost creation failed")
 force.technologies["compost-upgrade"].researched=true
 local cheap_before=force.recipes["cheap-retrovirus"].enabled
 remote.call("pywiki_turd_page","new_turd",{skip_gui=true,player_index=player.index,master_tech_name="compost-upgrade",sub_tech_name="humus"})
 local replacement=remote.call("pywiki_turd_page","get_machine_replacement",force.index,"compost-plant-mk01")
 local upgraded=surface.find_entities_filtered{name="compost-plant-mk01-turd",force=force}
 log(string.format("HF_TURD machine prior_valid=%s replacement=%s actual=%d cheap_before=%s cheap_after=%s",tostring(compost.valid),tostring(replacement),#upgraded,tostring(cheap_before),tostring(force.recipes["cheap-retrovirus"].enabled)))
 assert(not compost.valid and replacement=="compost-plant-mk01-turd" and #upgraded==1,"machine replacement mismatch")
 assert(not cheap_before and force.recipes["cheap-retrovirus"].enabled,"upgrade did not unlock recipe")
end
script.on_event(defines.events.on_tick,function(event)
 if event.tick~=1 then return end
 local ok,err=pcall(run)
 if not ok then log("HF_TURD ERROR "..tostring(err)) end
 script.finish_test(ok)
end)
