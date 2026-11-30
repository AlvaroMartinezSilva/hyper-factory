-- Standalone experimental integer batch engine; it does not depend on Factorio APIs.
local engine = {}
local MAX = 2147483647

local function whole(value, minimum)
  return type(value) == "number" and value == value and value >= minimum and value <= MAX and value == math.floor(value)
end

local function validate_amounts(amounts, capacity)
  assert(type(amounts) == "table", "recipe amounts must be a table")
  for item, amount in pairs(amounts) do
    assert(type(item) == "string" and item ~= "", "invalid item")
    assert(whole(amount, 1), "recipe amount must be a positive bounded integer")
    assert(whole(capacity[item], 0), "recipe material must have a bounded capacity")
  end
end

function engine.validate(state, processes)
  assert(type(state) == "table" and type(state.inventory) == "table" and type(state.capacity) == "table", "invalid state")
  assert(whole(state.energy, 0), "energy must be a nonnegative bounded integer")
  assert(type(processes) == "table", "invalid processes")
  local count, maximum = 0, 0
  for index in pairs(processes) do
    assert(whole(index, 1), "process indices must be positive integers")
    count = count + 1
    if index > maximum then maximum = index end
  end
  assert(count == maximum, "process indices must be contiguous")
  for item, capacity in pairs(state.capacity) do
    assert(type(item) == "string" and item ~= "" and whole(capacity, 0), "invalid capacity")
    assert(whole(state.inventory[item] or 0, 0) and (state.inventory[item] or 0) <= capacity, "invalid inventory")
  end
  for item, amount in pairs(state.inventory) do
    assert(whole(state.capacity[item], 0) and whole(amount, 0) and amount <= state.capacity[item], "inventory lacks capacity")
  end
  for _, process in ipairs(processes) do
    assert(type(process) == "table" and whole(process.energy, 0), "invalid process energy")
    validate_amounts(process.inputs, state.capacity)
    validate_amounts(process.outputs, state.capacity)
    assert(next(process.inputs) ~= nil, "empty-input processes are unsupported")
  end
end

-- At most one full batch per process per call, in array order. No partial batches.
function engine.step(state, processes)
  engine.validate(state, processes)
  local completed = 0
  for _, process in ipairs(processes) do
    local possible = state.energy >= process.energy
    if possible then
      for item, needed in pairs(process.inputs) do
        if (state.inventory[item] or 0) < needed then possible = false; break end
      end
    end
    if possible then
      for item, produced in pairs(process.outputs) do
        local after = (state.inventory[item] or 0) - (process.inputs[item] or 0) + produced
        if after > state.capacity[item] then possible = false; break end
      end
    end
    if possible then
      for item, amount in pairs(process.inputs) do state.inventory[item] = (state.inventory[item] or 0) - amount end
      for item, amount in pairs(process.outputs) do state.inventory[item] = (state.inventory[item] or 0) + amount end
      state.energy = state.energy - process.energy
      completed = completed + 1
    end
  end
  return completed
end

return engine
