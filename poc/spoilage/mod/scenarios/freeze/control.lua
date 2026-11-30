local function show(label, inv)
  for i = 1, #inv do
    local s=inv[i]
    if s.valid_for_read then log("HYPER_FREEZE " .. label .. " slot=" .. i .. " item=" .. s.name .. " count=" .. s.count .. " spoil=" .. string.format("%.8f",s.spoil_percent) .. " spoil_tick=" .. s.spoil_tick) end
  end
end
script.on_init(function()
 storage.frozen=game.create_inventory(1)
 storage.control=game.create_inventory(1)
 storage.exited=game.create_inventory(1)
 assert(storage.frozen.insert{name="yumako-mash",count=10,spoil_percent=0.7} == 10)
 assert(storage.control.insert{name="yumako-mash",count=10,spoil_percent=0.7} == 10)
 show("initial-frozen",storage.frozen); show("initial-control",storage.control)
end)
script.on_event(defines.events.on_tick,function(event)
  if event.tick > 0 and event.tick <= 400 then
    local s=storage.frozen[1]
    if s.valid_for_read then s.spoil_tick=s.spoil_tick+1 end
  end
  if event.tick==400 then
    assert(math.abs(storage.frozen[1].spoil_percent - 0.7) < 0.000001, "frozen stack age changed")
    assert(storage.control[1].spoil_percent > 0.73, "control stack did not age")
    show("before-exit-frozen",storage.frozen); show("control",storage.control)
    local count=storage.frozen[1].count
    assert(storage.exited.insert(storage.frozen[1])==count)
    storage.frozen[1].clear()
    assert(not storage.frozen[1].valid_for_read, "source not emptied")
    assert(storage.exited[1].count == count, "transfer lost items")
    assert(math.abs(storage.exited[1].spoil_percent - 0.7) < 0.000001, "exit changed age")
    show("after-exit",storage.exited)
  elseif event.tick==500 then
    assert(storage.exited[1].count == 10, "exit count changed")
    assert(storage.exited[1].spoil_percent > 0.70, "exit did not resume aging")
    show("after-100-ticks-outside",storage.exited)
    script.finish_test(true)
  end
end)
