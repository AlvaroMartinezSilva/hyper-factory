script.on_event(defines.events.on_tick,function(event)
 if event.tick ~= 10 then return end
 local player=assert(game.get_player(1))
 assert(remote.call("hyper-fixture-helper","create",player.index))
 local f=assert(remote.call("fp-interface","export_current_factory",player.index))
 assert(f.class=="Factory" and f.name=="Hyper test gears")
 assert(f.items[1].proto.name=="iron-gear-wheel" and f.items[1].amount==60)
 assert(f.top_floor.class=="Floor" and #f.top_floor.lines==1)
 local l=f.top_floor.lines[1]
 assert(l.recipe.proto.name=="iron-gear-wheel")
 assert(l.machine.proto.name=="assembling-machine-1" and math.abs(l.machine.amount-60)<0.000001)
 assert(l.products[1].proto.name=="iron-gear-wheel" and math.abs(l.products[1].amount-60)<0.000001)
 local inputs={}
 for _,item in ipairs(l.ingredients) do inputs[item.proto.name]=item.amount end
 assert(math.abs(inputs["iron-plate"]-120)<0.000001)
 assert(math.abs(inputs["custom-electric-power"]-4650000)<0.000001)
 log("HYPER_FP_REAL_ASSERTIONS passed")
 script.finish_test(true)
end)
