data:extend({
  {
    type = "int-setting", name = "hyper-factory-update-interval", setting_type = "runtime-global",
    default_value = 60, minimum_value = 10, maximum_value = 600, order = "a",
  },
  {
    type = "int-setting", name = "hyper-factory-buffer-intervals", setting_type = "runtime-global",
    default_value = 4, minimum_value = 1, maximum_value = 100, order = "b",
  },
  {
    type = "double-setting", name = "hyper-factory-energy-surcharge", setting_type = "runtime-global",
    default_value = 10, minimum_value = 0, maximum_value = 1000, order = "c",
  },
  {
    type = "bool-setting", name = "hyper-factory-require-frame", setting_type = "runtime-global",
    default_value = true, order = "d",
  },
})
