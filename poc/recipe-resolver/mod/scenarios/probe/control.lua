local resolver=require("__hyper-recipe-resolver-poc__/resolver")
local function cp(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=cp(x) end return t end
local function rejected(fn,label) local ok=pcall(fn);assert(not ok,label .. " unexpectedly accepted") end
script.on_event(defines.events.on_tick,function(event)
 if event.tick~=10 then return end
 local p=assert(game.get_player(1));assert(remote.call("hyper-fp-py-helper","create",p.index))
 local factory=assert(remote.call("fp-interface","export_current_factory",p.index));local line=factory.top_floor.lines[1]
 local recipe=assert(prototypes.recipe["numal-mk02"]);local machine=assert(prototypes.entity["rc-mk01"]);local module=assert(prototypes.item["numal"])
 local catalog={recipe={name=recipe.name,energy=recipe.energy,ingredients=recipe.ingredients,products=recipe.products},machine={name=machine.name,speed=machine.get_crafting_speed("normal"),slots=machine.module_inventory_size,effect_receiver=machine.effect_receiver},module={name=module.name,effects=module.get_module_effects("normal")}}
 local result=resolver.resolve(line,catalog)
 assert(helpers.table_to_json(result.recipe.ingredients)==helpers.table_to_json(recipe.ingredients),"ingredient metadata differs")
 assert(helpers.table_to_json(result.recipe.products)==helpers.table_to_json(recipe.products),"product metadata differs")
 assert(helpers.table_to_json(result.machine.effect_receiver)==helpers.table_to_json(machine.effect_receiver),"effect receiver differs")
 local ins={} for _,x in ipairs(result.recipe.ingredients) do ins[x.name]=x.amount end
 local outs={} for _,x in ipairs(result.recipe.products) do outs[x.name]=x end
 assert(ins.numal==2 and ins["water-barrel"]==15 and result.recipe.energy==30)
 assert(outs["numal-mk02"].independent_probability==0.005 and outs.numal.independent_probability==0.5 and outs.numal.ignored_by_productivity==1)
 assert(result.machine.name=="rc-mk01" and result.machine.speed==0.5 and result.machine.slots==2)
 assert(result.modules[1].name=="numal" and result.modules[1].count==1 and result.modules[1].effects.speed==1 and result.modules[1].effects.pollution==1)
 rejected(function() local x=cp(catalog); x.recipe.products[1].shared_probability.max=0.5;resolver.resolve(line,x) end,"correlation")
 rejected(function() local x=cp(catalog); x.recipe.ingredients[1].type="fluid";resolver.resolve(line,x) end,"fluid")
 rejected(function() local x=cp(catalog); x.recipe.products[1].unsupported_feature=true;resolver.resolve(line,x) end,"product schema")
 rejected(function() local x=cp(catalog); x.recipe.name="wrong";resolver.resolve(line,x) end,"recipe mismatch")
 rejected(function() local x=cp(line); x.machine.module_set.modules[1].proto.name="speed-module";resolver.resolve(x,catalog) end,"module")
 log("HYPER_RECIPE_RESOLVER_RESULT "..helpers.table_to_json(result))
 log("HYPER_RECIPE_RESOLVER_ASSERTIONS passed")
 script.finish_test(true)
end)
