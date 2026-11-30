script.on_init(function()
  local surface = game.surfaces.nauvis
  local entity = surface.create_entity{name="hyper-poc-container", position={0,0}, force="player"}
  assert(entity and entity.valid, "fixed prototype creation failed")
  local inventory = game.create_inventory(3)
  assert(inventory[1].set_stack{name="blueprint", count=1})
  local blueprint = inventory[1]
  blueprint.create_blueprint{surface=surface, force="player", area={{-1,-1},{1,1}}}
  local entities = blueprint.get_blueprint_entities()
  assert(entities and #entities == 1 and entities[1].name == "hyper-poc-container", "blueprint failed")
  blueprint.set_blueprint_entity_tags(1, {design_version=7})
  local encoded=blueprint.export_stack()
  assert(inventory[2].set_stack{name="blueprint",count=1})
  assert(inventory[2].import_stack(encoded)==0, "blueprint import failed")
  assert(inventory[2].get_blueprint_entity_tags(1).design_version==7, "tags lost")
  assert(inventory[3].set_stack{name="hyper-poc-perishable",count=1})
  storage.inventory=inventory
  storage.spoil_tick=inventory[3].spoil_tick
  assert(storage.spoil_tick > game.tick, "spoil tick missing")
  log("HYPER_POC fixed prototype and blueprint tags passed; spoil_tick=" .. storage.spoil_tick)
end)
script.on_event(defines.events.on_tick, function(event)
  if event.tick == 180 then
    local stack=storage.inventory[3]
    assert(stack.valid_for_read and stack.name=="iron-plate", "inventory did not spoil as expected")
    log("HYPER_POC PASS: inventory item spoiled to iron-plate")
    script.finish_test(true)
  end
end)
