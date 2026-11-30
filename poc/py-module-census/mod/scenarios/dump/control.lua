-- Dumps final runtime prototypes relevant to module dependence. Read-only; writes one JSON file to script-output.
local function get(o,k) local ok,v=pcall(function() return o[k] end) if ok then return v end return nil end
local function call(o,k,...) local f=get(o,k); if not f then return nil end local args={...}; local ok,v=pcall(function() return f(table.unpack(args)) end) if ok then return v end return nil end
local function names(t)
 if t==nil then return nil end
 local out={}
 for k,v in pairs(t) do
  if type(v)=="string" then out[#out+1]=v
  elseif type(k)=="string" and v==true then out[#out+1]=k
  else local n=get(v,"name"); if n then out[#out+1]=n end end
 end
 table.sort(out) return out
end
local function keys(t) if type(t)~="table" then return t end local out={} for k in pairs(t) do out[#out+1]=k end table.sort(out) return out end

local function dump()
 local unlocked_by={}
 for name,tech in pairs(prototypes.technology) do
  for _,e in pairs(get(tech,"effects") or {}) do
   if e.type=="unlock-recipe" then unlocked_by[e.recipe]=unlocked_by[e.recipe] or {}; table.insert(unlocked_by[e.recipe],name) end
  end
 end
 local recipes={}
 for name,r in pairs(prototypes.recipe) do
  recipes[name]={
   categories=names(get(r,"categories")), on_crafted_event=get(r,"on_crafted_event")~=nil,
   alternative_unlock_methods=names(get(r,"alternative_unlock_methods")), trash=get(r,"trash"),
   preserve_products_in_machine_output=get(r,"preserve_products_in_machine_output"), energy=get(r,"energy"), hidden=get(r,"hidden"), enabled=get(r,"enabled"),
   is_parameter=get(r,"is_parameter"), allowed_module_categories=keys(get(r,"allowed_module_categories")),
   allowed_effects=get(r,"allowed_effects"), maximum_productivity=get(r,"maximum_productivity"),
   emissions_multiplier=get(r,"emissions_multiplier"), ingredients=get(r,"ingredients"), products=get(r,"products"),
   main_product=get(r,"main_product") and get(r,"main_product").name or nil,
   surface_conditions=get(r,"surface_conditions"), unlocked_by=unlocked_by[name],
  }
 end
 local machines={}
 for name,e in pairs(prototypes.entity) do
  local cats=get(e,"crafting_categories"); local slots=get(e,"module_inventory_size")
  local res=get(e,"resource_categories")
  if cats or res or (slots and slots>0) or e.type=="beacon" or e.type=="lab" then
   local energy_source=nil
   if get(e,"electric_energy_source_prototype") then energy_source="electric"
   elseif get(e,"burner_prototype") then energy_source="burner"
   elseif get(e,"heat_energy_source_prototype") then energy_source="heat"
   elseif get(e,"fluid_energy_source_prototype") then energy_source="fluid"
   elseif get(e,"void_energy_source_prototype") then energy_source="void" end
   machines[name]={
    type=e.type, hidden=get(e,"hidden"), crafting_categories=keys(cats), resource_categories=keys(res),
    crafting_speed=call(e,"get_crafting_speed"), mining_speed=get(e,"mining_speed"),
    module_slots=slots, allowed_effects=get(e,"allowed_effects"), allowed_module_categories=keys(get(e,"allowed_module_categories")),
    effect_receiver=get(e,"effect_receiver"), fixed_recipe=get(e,"fixed_recipe"),
    max_energy_usage=call(e,"get_max_energy_usage"), energy_source=energy_source,
    distribution_effectivity=get(e,"distribution_effectivity"), supply_area_distance=get(e,"get_supply_area_distance") and call(e,"get_supply_area_distance") or get(e,"supply_area_distance"),
    profile=get(e,"profile"), lab_inputs=get(e,"lab_inputs"),
    items_to_place=(function() local t={} for _,i in pairs(get(e,"items_to_place_this") or {}) do t[#t+1]=i.name end return t end)(),
   }
  end
 end
 local modules={}
 for name,i in pairs(prototypes.item) do
  if i.type=="module" then modules[name]={category=get(i,"category"),tier=get(i,"tier"),effects=get(i,"module_effects"),hidden=get(i,"hidden")} end
 end
 local active={} for n,v in pairs(script.active_mods) do active[n]=v end
 local interfaces={} for n,fns in pairs(remote.interfaces) do interfaces[n]=keys(fns) end
 local out={factorio=script.active_mods.base,mods=active,remote_interfaces=interfaces,recipes=recipes,machines=machines,modules=modules}
 helpers.write_file("py-module-census.json",helpers.table_to_json(out),false)
 local nr,nm,nmod=0,0,0 for _ in pairs(recipes) do nr=nr+1 end for _ in pairs(machines) do nm=nm+1 end for _ in pairs(modules) do nmod=nmod+1 end
 log("HYPER_CENSUS recipes="..nr.." machines="..nm.." modules="..nmod)
end
script.on_event(defines.events.on_tick,function(e)
 if e.tick==1 then
  local ok,err=pcall(dump)
  if not ok then log("HYPER_CENSUS ERROR "..tostring(err)) end
  log(ok and "HYPER_CENSUS_DONE" or "HYPER_CENSUS_FAILED")
  script.finish_test(ok)
 end
end)
