-- Construction robots deliver missing equipment: a factory whose plan needs two assembling machines asks for them
-- (an item request proxy on its input port); robots bring them from a storage chest, the factory takes them and
-- runs, and the request is gone.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info() return remote.call(HF, "info", storage.id) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  local src = assert(s.create_entity({ name = "hyper-test-source", position = { -6, -6 }, force = "player" }))
  src.energy = 1e12
  assert(s.create_entity({ name = "substation", position = { -3, -3 }, force = "player" }))
  local port = assert(s.create_entity({ name = "roboport", position = { -2, 2 }, force = "player" }))
  port.energy = port.electric_buffer_size or 1e8
  port.insert({ name = "construction-robot", count = 10 })
  local chest = assert(s.create_entity({ name = "storage-chest", position = { -6, 2.5 }, force = "player" }))
  chest.insert({ name = "assembling-machine-2", count = 5 })
  storage.chest = chest
  storage.id = remote.call(HF, "place", 1, { 6.5, 2.5 }, "player", nil)
  local ok, err = remote.call(HF, "add_lines", storage.id, { { machine = "assembling-machine-2", recipe = "iron-gear-wheel", count = 2 } })
  check(ok, "line added: " .. tostring(err))
end)

script.on_event(defines.events.on_tick, function(ev)
  if ev.tick == 120 then
    local proxies = game.surfaces.nauvis.find_entities_filtered({ name = "item-request-proxy" })
    say("proxies " .. #proxies .. " status " .. tostring(info().status))
    check(#proxies == 1, "the factory asks robots for its machines: " .. #proxies)
  elseif ev.tick > 120 and ev.tick % 60 == 0 then
    local i = info()
    if (i.multiplier or 0) >= 1 and not i.needs then
      check(storage.chest.get_item_count("assembling-machine-2") == 3, "two machines taken from storage, left " .. storage.chest.get_item_count("assembling-machine-2"))
      local proxies = game.surfaces.nauvis.find_entities_filtered({ name = "item-request-proxy" })
      check(#proxies == 0, "the request is gone once delivered: " .. #proxies)
      say(string.format("RESULT delivered by robots at tick %d, status %s", ev.tick, tostring(i.status)))
      say("ASSERTIONS PASSED")
      script.finish_test(true)
    elseif ev.tick >= 3600 then
      error("ASSERT robots did not deliver: status " .. tostring(i.status) .. " multiplier " .. tostring(i.multiplier))
    end
  end
end)
