script.on_event(defines.events.on_tick,function(event)
 if event.tick ~= 10 then return end
 local p=assert(game.get_player(1))
 assert(remote.call("hyper-fixture-helper","create",p.index))
 local f=assert(remote.call("fp-interface","export_current_factory",p.index))
 local l=f.top_floor.lines[1]
 log("HYPER_FP_MODULES " .. helpers.table_to_json(l))
 assert(l.machine.proto.name=="assembling-machine-3")
 assert(l.machine.module_set.modules[1].proto.name=="speed-module" and l.machine.module_set.modules[1].amount==2)
 assert(l.beacon.proto.name=="beacon" and l.beacon.amount==1 and l.beacon.amount_per_machine==0.25)
 assert(l.beacon.module_set.modules[1].proto.name=="speed-module" and l.beacon.module_set.modules[1].amount==2)
 script.finish_test(true)
end)
