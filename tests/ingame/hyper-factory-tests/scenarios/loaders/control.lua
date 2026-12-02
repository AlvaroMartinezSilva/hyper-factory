-- Loaders (vanilla loader-1x1 and the 2x1 loader) placed at the building's east output port must unload it.
-- Regression: the port lacked the "player-creation" flag, which loaders require to see a container.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.cases = {}
  for i, name in ipairs({ "loader-1x1", "loader" }) do
    local id = remote.call(HF, "place", 1, { 20.5 + (i - 1) * 40, 0.5 }, "player", nil)
    local out = remote.call(HF, "info", id).output
    local inv = out.get_inventory(defines.inventory.chest)
    inv.insert({ name = "iron-plate", count = 400 })
    local ox, oy = out.position.x, out.position.y
    local dx = (name == "loader") and 1.5 or 1.0
    s.create_entity({ name = name, position = { ox + dx, oy }, direction = defines.direction.east, type = "output", force = "player" })
    for k = 1, 6 do s.create_entity({ name = "transport-belt", position = { ox + dx + 1.0 + k, oy }, direction = defines.direction.east, force = "player" }) end
    storage.cases[#storage.cases + 1] = { name = name, inv = inv }
  end
end)
script.on_event(defines.events.on_tick, function(e)
  if e.tick == 200 then
    local ok = true
    for _, c in ipairs(storage.cases) do
      local left = c.inv.get_item_count("iron-plate")
      say(c.name .. " left " .. left .. " of 400")
      if left >= 400 then ok = false; say("FAIL: " .. c.name .. " unloaded nothing") end
    end
    if ok then say("ASSERTIONS PASSED") end
    script.finish_test(ok)
  end
end)
