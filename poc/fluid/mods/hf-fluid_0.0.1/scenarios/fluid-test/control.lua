local function run()
  local surface = game.surfaces[1]
  local tank = surface.create_entity{name="storage-tank", position={0,0}, force="player"}
  assert(tank and tank.valid, "could not create storage tank")
  assert(#tank.fluidbox == 1, "unexpected native fluidbox count")
  local n1 = tank.insert_fluid{name="water", amount=100, temperature=20}
  local n2 = tank.insert_fluid{name="water", amount=100, temperature=80}
  local mixed = tank.fluidbox[1]
  log(string.format("HF_FLUID mix inserted1=%.4f inserted2=%.4f amount=%.4f temp=%.4f", n1,n2,mixed.amount,mixed.temperature))
  assert(n1 == 100 and n2 == 100 and math.abs(mixed.amount-200)<0.001, "insert amounts incorrect")
  assert(math.abs(mixed.temperature-50)<0.001, "unexpected temperature mixing")
  local wrong = tank.insert_fluid{name="crude-oil", amount=100, temperature=25}
  assert(wrong == 0, "different fluids mixed")
  local before = tank.fluidbox[1].amount
  local inserted = tank.insert_fluid{name="water",amount=1000000,temperature=50}
  local after = tank.fluidbox[1].amount
  log(string.format("HF_FLUID incompatible=%.4f before=%.4f inserted=%.4f after=%.4f",wrong,before,inserted,after))
  assert(inserted > 0 and inserted < 1000000 and math.abs(after-before-inserted)<0.01, "capacity accounting failed")
  local removed = tank.remove_fluid{name="water",amount=1000000}
  log(string.format("HF_FLUID removed=%.4f remaining=%s",removed,tostring(tank.fluidbox[1])))
  assert(math.abs(removed-after)<0.01 and tank.fluidbox[1] == nil, "remove accounting failed")
end
script.on_init(function()
 local ok, err=pcall(run)
 if not ok then log("HF_FLUID ERROR "..tostring(err)) end
 script.finish_test(ok)
end)
