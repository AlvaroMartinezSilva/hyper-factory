script.on_event(defines.events.on_tick,function(event)
 if event.tick~=10 then return end
 local p=assert(game.get_player(1)); assert(remote.call("hyper-fp-py-helper","create",p.index))
 local f=assert(remote.call("fp-interface","export_current_factory",p.index)); assert(#f.top_floor.lines==1)
 local l=f.top_floor.lines[1]; local recipe=assert(prototypes.recipe["numal-mk02"])
 local machine=assert(prototypes.entity["rc-mk01"]); local module=assert(prototypes.item["numal"])
 assert(l.recipe.proto.name==recipe.name and l.machine.proto.name==machine.name)
 assert(l.machine.module_set.modules[1].proto.name==module.name and l.machine.module_set.modules[1].amount==1)
 local native_input={} for _,row in ipairs(recipe.ingredients) do native_input[row.name]=row.amount end
 local native_output={} for _,row in ipairs(recipe.products) do native_output[row.name]=row end
 assert(native_input["numal"]==2 and native_input["water-barrel"]==15 and native_input["bedding"]==10 and native_input["guts"]==5 and native_input["caged-mukmoux"]==1)
 assert(native_output["numal-mk02"].independent_probability==0.005 and native_output["numal"].independent_probability==0.5)
 assert(native_output["numal"].ignored_by_productivity==1)
 local fp_input={} for _,row in ipairs(l.ingredients) do fp_input[row.proto.name]=row.amount end
 local fp_output={} for _,row in ipairs(l.products) do fp_output[row.proto.name]=row.amount end
 assert(fp_output["numal-mk02"]==1 and fp_input["water-barrel"]==3000 and fp_input["bedding"]==2000 and fp_input["guts"]==1000 and fp_input["caged-mukmoux"]==200)
 assert(fp_input["numal"]==300 and fp_output["numal"]==nil, "unexpected FP numal net flow")
 assert(recipe.energy==30 and machine.get_crafting_speed("normal")==0.5 and machine.module_inventory_size==2)
 assert(module.get_module_effects("normal").speed==1 and module.get_module_effects("normal").pollution==1)
 log("HYPER_FP_PY_EXPORT " .. helpers.table_to_json(f))
 log("HYPER_FP_PY_NATIVE recipe_energy="..recipe.energy.." crafting_speed="..machine.get_crafting_speed("normal").." module_slots="..machine.module_inventory_size)
 log("HYPER_FP_PY_NATIVE ingredients="..helpers.table_to_json(recipe.ingredients))
 log("HYPER_FP_PY_NATIVE products="..helpers.table_to_json(recipe.products))
 log("HYPER_FP_PY_NATIVE module_effects="..helpers.table_to_json(module.get_module_effects("normal")))
 log("HYPER_FP_PY_ASSERTIONS passed native comparisons and net-flow assertions")
 script.finish_test(true)
end)
