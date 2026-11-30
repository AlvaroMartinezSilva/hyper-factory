local machine = table.deepcopy(data.raw["assembling-machine"]["assembling-machine-3"])
machine.name = "hyper-spoilage-test-assembler"
machine.crafting_categories = {"organic"}
data:extend({machine})
