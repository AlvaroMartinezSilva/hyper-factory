local function log_stacks(label, inv)
  for i = 1, #inv do
    local stack = inv[i]
    if stack.valid_for_read then
      log("HYPER_SPOILAGE " .. label .. " slot=" .. i .. " item=" .. stack.name .. " count=" .. stack.count .. " spoil=" .. string.format("%.6f", stack.spoil_percent))
    end
  end
end
script.on_init(function()
  local force = game.forces.player
  force.recipes.bioflux.enabled = true
  storage.machines = {}
  for i, age in ipairs({0.1, 0.7}) do
    local machine = game.surfaces.nauvis.create_entity{name="hyper-spoilage-test-assembler", position={i*8,0}, force=force}
    assert(machine and machine.set_recipe("bioflux"))
    local input = machine.get_inventory(defines.inventory.crafter_input)
    assert(input.insert{name="yumako-mash",count=15,spoil_percent=age} == 15)
    assert(input.insert{name="jelly",count=12,spoil_percent=age} == 12)
    log_stacks("input-" .. i, input)
    storage.machines[i] = machine
  end
  local source = game.create_inventory(2)
  local target = game.create_inventory(2)
  source[1].set_stack{name="yumako-mash",count=10,spoil_percent=0.1}
  source[2].set_stack{name="yumako-mash",count=10,spoil_percent=0.7}
  log_stacks("transfer-source-before", source)
  assert(target.insert(source[1]) == 10)
  assert(target.insert(source[2]) == 10)
  assert(target[1].valid_for_read and target[1].name == "yumako-mash" and target[1].count == 20, "unexpected merged stack")
  assert(math.abs(target[1].spoil_percent - 0.4) < 0.0001, "unexpected merged age")
  log_stacks("transfer-target-after", target)
  source.destroy(); target.destroy()
end)
script.on_event(defines.events.on_tick, function(event)
  for _, machine in ipairs(storage.machines) do machine.energy = 5000000 end
  if event.tick == 500 then
    for i, machine in ipairs(storage.machines) do
      local output = machine.get_inventory(defines.inventory.crafter_output)
      assert(output[1].valid_for_read and output[1].name == "bioflux" and output[1].count > 0, "missing bioflux")
      local expected = i == 1 and 0.1 or 0.7
      assert(math.abs(output[1].spoil_percent - expected) < 0.01, "unexpected output age")
      log_stacks("output-" .. i, output)
    end
    script.finish_test(true)
  end
end)
