-- Strict metadata experiment for one observed Factory Planner 2.1.22 contract.
-- No Factorio API calls and no production or resource transfers occur here.
local A = {}
local function need(ok, message) if not ok then error(message, 0) end end
local function obj(v, name) need(type(v)=="table", name .. " must be a table"); return v end
local function fields(value, name, names)
  local allowed={}
  for field in string.gmatch(names, "[^,]+") do allowed[field]=true end
  for field in pairs(value) do need(allowed[field], name .. " has unsupported field " .. tostring(field)) end
end
local function number(v, name, minimum)
  need(type(v)=="number" and v==v and v~=math.huge and v~=-math.huge and v>=minimum, name .. " invalid")
  return v
end
local function dense(v, name)
  obj(v,name); local n=0
  for k in pairs(v) do need(type(k)=="number" and k>=1 and k==math.floor(k),name.." invalid index"); n=n+1 end
  for i=1,n do need(v[i]~=nil,name.." has a gap") end
  return n
end
local function proto(v, name, data_type)
  obj(v,name); fields(v,name,"name,category,data_type,simplified"); need(type(v.name)=="string" and v.name~="",name.." name invalid")
  need(v.data_type==data_type and v.simplified==true,name.." schema unsupported")
  return v.name
end
local function quality(v)
  need(proto(v,"quality","qualities")=="normal", "unsupported quality")
end
local function modules(set, limit)
  obj(set,"module set"); fields(set,"module set","class,modules"); need(set.class=="ModuleSet","module set class unsupported")
  local entries=obj(set.modules,"modules"); local n=dense(entries,"modules")
  local out,total={},0
  for i=1,n do
    local m=obj(entries[i],"module"); fields(m,"module","class,proto,quality_proto,amount"); need(m.class=="Module","module class unsupported")
    local name=proto(m.proto,"module prototype","modules"); need(name=="speed-module" and m.proto.category=="speed", "unsupported module")
    quality(m.quality_proto); local count=number(m.amount,"module amount",1)
    need(count==math.floor(count),"fractional module count"); total=total+count
    out[i]={name=name,quality="normal",count=count}
  end
  need(total<=limit,"module slots exceeded"); return out
end
local function material_list(list, name)
  local n=dense(list,name); local result={}
  for i=1,n do
    local row=obj(list[i],name.." row"); fields(row,name.." row","class,proto,amount,target_amount,required_amount"); need(row.class=="SimpleItem",name.." item class unsupported")
    local id=proto(row.proto,name.." prototype","items")
    need((id=="iron-gear-wheel" or id=="iron-plate") and row.proto.category=="item" or id=="custom-electric-power" and row.proto.category=="entity", "unsupported material")
    need(result[id]==nil,"duplicate material")
    result[id]=number(row.amount,name.." amount",0)
  end
  return result
end
function A.parse(version, f)
  need(version=="2.1.22","unsupported Factory Planner version")
  obj(f,"factory"); fields(f,"factory","class,name,blueprint_strings,notes,productivity_boni,items,top_floor"); need(f.class=="Factory", "unsupported factory class")
  need(type(f.name)=="string","factory name missing")
  obj(f.productivity_boni,"productivity bonuses"); need(next(f.productivity_boni)==nil,"productivity bonuses unsupported")
  local targets=obj(f.items,"factory items"); need(dense(targets,"factory items")==1,"exactly one target required")
  local target=obj(targets[1],"target"); fields(target,"target","class,proto,category,definition,active,amount"); need(target.class=="FactoryItem" and target.category=="product" and target.active==true,"unsupported target")
  need(proto(target.proto,"target prototype","items")=="iron-gear-wheel" and target.proto.category=="item","unsupported target item")
  local definition=obj(target.definition,"target definition"); fields(definition,"target definition","type,amount"); need(definition.type=="amount","unsupported target definition")
  number(definition.amount,"target definition amount",0); number(target.amount,"target amount",0)
  local floor=obj(f.top_floor,"floor"); fields(floor,"floor","class,level,solver,lines,products,ingredients,gaussian_free_items,simplex_item_weights"); need(floor.class=="Floor" and floor.level==1 and floor.solver=="sequential","unsupported floor")
  local lines=obj(floor.lines,"lines"); need(dense(lines,"lines")==1,"exactly one line required")
  local line=obj(lines[1],"line"); fields(line,"line","class,recipe,done,active,machine,beacon,comment,products,ingredients"); need(line.class=="Line" and line.active==true,"unsupported line")
  local recipe=obj(line.recipe,"recipe"); fields(recipe,"recipe","class,proto,temperatures"); need(recipe.class=="Recipe" and proto(recipe.proto,"recipe prototype","recipes")=="iron-gear-wheel","unsupported recipe")
  local temperatures=obj(recipe.temperatures,"temperatures"); need(next(temperatures)==nil,"recipe temperatures unsupported")
  local m=obj(line.machine,"machine"); fields(m,"machine","class,proto,quality_proto,fuel,module_set,amount"); need(m.class=="Machine","unsupported machine class")
  local machine=proto(m.proto,"machine prototype","machines")
  need((machine=="assembling-machine-1" or machine=="assembling-machine-3") and m.proto.category=="crafting","unsupported machine")
  quality(m.quality_proto); need(m.fuel==nil,"fuel unsupported")
  local amount=number(m.amount,"machine amount",0); need(amount>0,"machine count must be positive")
  local parsed_modules=modules(m.module_set,machine=="assembling-machine-3" and 4 or 0)
  local beacon=nil
  if line.beacon~=nil then
    local b=obj(line.beacon,"beacon"); fields(b,"beacon","class,proto,quality_proto,amount,amount_per_machine,module_set"); need(b.class=="Beacon" and proto(b.proto,"beacon prototype","beacons")=="beacon","unsupported beacon")
    quality(b.quality_proto); local count=number(b.amount,"beacon coverage",1); need(count==math.floor(count),"fractional beacon coverage")
    local ratio=number(b.amount_per_machine,"beacon ratio",0); need(ratio>0,"beacon ratio must be positive")
    beacon={name="beacon",quality="normal",coverage=count,ratio=ratio,modules=modules(b.module_set,2)}
  end
  local products=material_list(line.products,"products")
  local inputs=material_list(line.ingredients,"ingredients")
  need(products["iron-gear-wheel"]~=nil and products["iron-plate"]==nil and products["custom-electric-power"]==nil,"unsupported products")
  need(inputs["iron-plate"]~=nil and inputs["custom-electric-power"]~=nil and inputs["iron-gear-wheel"]==nil,"unsupported inputs")
  return {source_version=version,name=f.name,target=target.amount,recipe="iron-gear-wheel",machine={name=machine,quality="normal",amount=amount,modules=parsed_modules},beacon=beacon,products=products,inputs=inputs}
end
return A
