script.on_event(defines.events.on_tick,function(event)
 if event.tick ~= 10 then return end
 local player=assert(game.get_player(1))
 assert(remote.call("hyper-fixture-helper","create",player.index))
 local f=assert(remote.call("fp-interface","export_current_factory",player.index),"nil factory")
 assert(f.class=="Factory")
 assert(f.top_floor and #f.top_floor.lines==1,"line missing")
 local l=f.top_floor.lines[1]
 log("HYPER_FP_REAL " .. helpers.table_to_json(f))
 assert(l.recipe.proto.name=="iron-gear-wheel","unexpected recipe")
 assert(l.machine.proto.name and l.machine.amount and l.machine.amount>0,"machine missing or zero")
 script.finish_test(true)
end)
