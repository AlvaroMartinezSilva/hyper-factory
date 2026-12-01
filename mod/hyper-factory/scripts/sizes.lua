-- Building sizes, shared by the data stage (prototypes) and the runtime (port layout, plan fit).
-- `fluids`: how many fluid inputs, and as many fluid outputs, fit on the building's edges. The input edges also keep
-- one tile for the heat port and at least two for item ports.
return {
  { name = "hyper-factory", label = "Small", size = 5, fluids = 6, chest = "wooden-chest" },
  { name = "hyper-factory-medium", label = "Medium", size = 7, fluids = 8, chest = "iron-chest" },
  { name = "hyper-factory-large", label = "Large", size = 9, fluids = 12, chest = "steel-chest" },
}
