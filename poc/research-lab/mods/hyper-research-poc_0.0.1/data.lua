local function technology(name)
  return {type="technology", name=name, icon="__base__/graphics/technology/automation.png", icon_size=256,
    effects={}, unit={count=10, ingredients={{"automation-science-pack",1}}, time=1}, order="z"}
end
data:extend({technology("hyper-poc-a"),technology("hyper-poc-b")})
