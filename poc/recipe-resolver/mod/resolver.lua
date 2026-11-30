-- Pure, deliberately narrow example of resolving native recipe descriptors.
-- This is not a simulator, tech checker or a generic third-party-mod adapter.
local R={}
local function need(ok,message) if not ok then error(message,0) end end
local function obj(v,n) need(type(v)=="table",n.." must be a table");return v end
local function finite(v,n,min,max) need(type(v)=="number" and v==v and v~=math.huge and v~=-math.huge and v>=min and (max==nil or v<=max),n.." invalid");return v end
local function list(v,n)
 obj(v,n);local count=0
 for k in pairs(v) do need(type(k)=="number" and k>=1 and k==math.floor(k),n.." invalid key");count=count+1 end
 for i=1,count do need(v[i]~=nil,n.." has a gap") end
 return count
end
local function fields(v,allowed,n) for k in pairs(v) do need(allowed[k],n.." unsupported field "..tostring(k)) end end
local function cp(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=cp(x) end return t end
local ing_fields={type=true,name=true,amount=true}
local prod_fields={type=true,name=true,amount=true,independent_probability=true,shared_probability=true,ignored_by_productivity=true,affected_by_quality=true}
local effect_fields={speed=true,pollution=true}
function R.resolve(line,catalog)
 obj(line,"planner line");obj(catalog,"native catalog")
 need(line.class=="Line" and line.active==true,"inactive or invalid planner line")
 local rp=obj(obj(line.recipe,"planner recipe").proto,"recipe ref")
 need(rp.data_type=="recipes" and rp.name=="numal-mk02", "unsupported recipe")
 local ref=obj(line.machine,"planner machine");local mp=obj(ref.proto,"machine ref")
 need(mp.data_type=="machines" and mp.name=="rc-mk01", "unsupported machine")
 need(obj(ref.quality_proto,"machine quality").name=="normal" and ref.fuel==nil and line.beacon==nil,"unsupported quality, fuel or beacon")
 local modules=obj(obj(ref.module_set,"module set").modules,"modules")
 need(list(modules,"modules")==1,"exactly one module required")
 local module=obj(modules[1],"module");need(obj(module.proto,"module ref").name=="numal" and obj(module.quality_proto,"module quality").name=="normal" and module.amount==1,"unsupported module")
 local recipe=obj(catalog.recipe,"native recipe"); local machine=obj(catalog.machine,"native machine"); local native_module=obj(catalog.module,"native module")
 need(recipe.name==rp.name and machine.name==mp.name and native_module.name==module.proto.name,"prototype name mismatch")
 local energy=finite(recipe.energy,"recipe time",0,nil);need(energy>0,"zero recipe time")
 local ingredients=obj(recipe.ingredients,"native ingredients");local products=obj(recipe.products,"native products")
 need(list(ingredients,"native ingredients")>0 and list(products,"native products")>0,"empty recipe unsupported")
 for _,x in ipairs(ingredients) do
  obj(x,"ingredient");fields(x,ing_fields,"ingredient");need(x.type=="item" and type(x.name)=="string" and x.name~="","unsupported ingredient")
  local n=finite(x.amount,"ingredient amount",1,nil);need(n==math.floor(n),"fractional item ingredient")
 end
 for _,x in ipairs(products) do
  obj(x,"product");fields(x,prod_fields,"product");need(x.type=="item" and type(x.name)=="string" and x.name~="","unsupported product")
  local n=finite(x.amount,"product amount",1,nil);need(n==math.floor(n),"fractional item product")
  finite(x.independent_probability,"product probability",0,1)
  local shared=obj(x.shared_probability,"shared probability");fields(shared,{min=true,max=true},"shared probability")
  need(shared.min==0 and shared.max==1,"correlated shared probabilities unsupported")
  if x.ignored_by_productivity~=nil then local ignored=finite(x.ignored_by_productivity,"ignored by productivity",0,n);need(ignored==math.floor(ignored),"fractional ignored amount") end
  if x.affected_by_quality~=nil then need(type(x.affected_by_quality)=="boolean","invalid quality flag") end
 end
 local speed=finite(machine.speed,"machine speed",0,nil);need(speed>0,"invalid machine speed")
 local slots=finite(machine.slots,"machine slots",1,nil);need(slots==math.floor(slots) and slots>=module.amount,"insufficient module slots")
 local effects=obj(native_module.effects,"module effects");fields(effects,effect_fields,"module effects")
 for name,value in pairs(effects) do finite(value,"module effect "..name,-1000000,1000000) end
 need(type(machine.effect_receiver)=="table","effect receiver missing")
 return {recipe={name=recipe.name,energy=energy,ingredients=cp(ingredients),products=cp(products)},machine={name=machine.name,quality="normal",speed=speed,slots=slots,effect_receiver=cp(machine.effect_receiver)},modules={{name=native_module.name,quality="normal",count=module.amount,effects=cp(effects)}}}
end
return R
