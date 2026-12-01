-- The input is a requester chest: fixed filtered slots and one logistic request section for what the plan needs
-- (missing machines and the ingredients), kept in step with the plan.
local HF = "hyper-factory"
local function say(msg) log("HYPER_TEST " .. msg) end
local function check(c, msg) if not c then error("ASSERT " .. msg, 2) end end
local function info() return remote.call(HF, "info", storage.id) end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 3); s.force_generate_chunk_requests()
  storage.id = remote.call(HF, "place", 1, { 20.5, 0.5 }, "player", nil)
  local ok, err = remote.call(HF, "add_lines", storage.id, { { machine = "assembling-machine-1", recipe = "iron-gear-wheel", count = 2 } })
  check(ok, "line added: " .. tostring(err))
end)

local function requested(section)
  local r = {}
  for _, f in ipairs(section.filters) do r[f.value.name] = f.min end
  return r
end

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 120 then
    local i = info()
    check(i.input.type == "logistic-container", "the input is a requester chest: " .. i.input.type)
    local section = i.input.get_logistic_sections().get_section(1)
    check(section, "a request section exists")
    local r = requested(section)
    say("request " .. serpent.line(r))
    check(r["assembling-machine-1"] == 2, "the two missing machines are requested")
    check(r["iron-plate"] == 200, "two stacks of iron plates are requested: " .. tostring(r["iron-plate"]))
    check(table_size(r) == 2, "one request section holds everything: " .. serpent.line(r))
    local inv = i.input.get_inventory(defines.inventory.chest)
    local function name_at(n) local f = inv.get_filter(n); return f and f.name end
    check(name_at(1) == "assembling-machine-1", "slot 1 is fixed to the machines: " .. tostring(name_at(1)))
    check(name_at(2) == "iron-plate" and name_at(21) == "iron-plate", "slots 2 to 21 are fixed to the plates")
    check(name_at(22) == nil, "the other slots are free")
    check(inv.get_bar() == 26, "the rest is closed with the bar but for a few spare slots: " .. tostring(inv.get_bar()))
    -- Delivering the machines (as robots would) drops them from the request.
    inv.insert({ name = "assembling-machine-1", count = 2 })
  elseif e.tick == 300 then
    local i = info()
    local r = requested(i.input.get_logistic_sections().get_section(1))
    check(r["assembling-machine-1"] == nil, "no machine request once they arrived: " .. serpent.line(r))
    check(r["iron-plate"] == 200, "the ingredient request stays")
    say("ASSERTIONS PASSED")
    script.finish_test(true)
  end
end)
