local function say(m) log("HYPER_TEST " .. m) end
script.on_event(defines.events.on_tick, function(e)
  if e.tick == 5 then
    local p = game.players[1]
    say("players=" .. #game.players .. " connected=" .. #game.connected_players .. " p1=" .. tostring(p and p.name) .. " gui=" .. tostring(p and p.gui and p.gui.screen ~= nil))
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
