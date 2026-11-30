local function run()
 local recipes, technologies, turd_entities, turd_recipes = 0,0,{},{}
 for _ in pairs(prototypes.recipe) do recipes=recipes+1 end
 for _ in pairs(prototypes.technology) do technologies=technologies+1 end
 for name in pairs(prototypes.entity) do if string.find(name,"turd",1,true) then turd_entities[#turd_entities+1]=name end end
 for name in pairs(prototypes.recipe) do if string.find(name,"turd",1,true) then turd_recipes[#turd_recipes+1]=name end end
 table.sort(turd_entities); table.sort(turd_recipes)
 log(string.format("HF_PY recipes=%d technologies=%d turd_entities=%d turd_recipes=%d",recipes,technologies,#turd_entities,#turd_recipes))
 log("HF_PY entity examples="..table.concat(turd_entities,", ",1,math.min(8,#turd_entities)))
 log("HF_PY recipe examples="..table.concat(turd_recipes,", ",1,math.min(8,#turd_recipes)))
 assert(recipes>1000 and technologies>100,"Py prototype counts unexpectedly small")
 assert(#turd_entities>0 and #turd_recipes>0,"no TURD-tagged examples detected")
 local researched=game.forces.player.technologies
 local count=0; for _ in pairs(researched) do count=count+1 end
 log(string.format("HF_PY player_force_technologies=%d",count))
 assert(count==technologies,"force technology count mismatch")
end
script.on_init(function()
 local ok,err=pcall(run)
 if not ok then log("HF_PY ERROR "..tostring(err)) end
 script.finish_test(ok)
end)
