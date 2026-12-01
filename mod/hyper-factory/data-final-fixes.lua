-- Fixed outputs of electric energy interfaces. The runtime API does not expose an interface prototype's
-- energy_production / energy_usage (get_max_energy_production returns its output flow limit), so they are read here,
-- after every mod has changed its prototypes, and handed to the control stage as mod data (J per tick).

local function per_tick(text)
  if type(text) == "number" then return text / 60 end
  if type(text) ~= "string" then return 0 end
  local num, prefix = text:match("^%s*([%d%.eE%+%-]+)%s*([kMGTPEZYRQ]?)W%s*$")
  if not num then return 0 end
  local scale = ({ [""] = 1, k = 1e3, M = 1e6, G = 1e9, T = 1e12, P = 1e15, E = 1e18, Z = 1e21, Y = 1e24, R = 1e27, Q = 1e30 })[prefix]
  return (tonumber(num) or 0) * scale / 60
end

local out = {}
for name, e in pairs(data.raw["electric-energy-interface"] or {}) do
  local src = e.energy_source or {}
  out[name] = {
    production = per_tick(e.energy_production),
    usage = per_tick(e.energy_usage),
    input = per_tick(src.input_flow_limit),
    output = src.output_flow_limit and per_tick(src.output_flow_limit) or nil,
  }
end

data:extend({ { type = "mod-data", name = "hyper-factory-eei", data = out } })
