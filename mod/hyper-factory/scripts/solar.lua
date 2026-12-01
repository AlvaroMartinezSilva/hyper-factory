-- Daylight model for solar-type generators. Pure Lua, no Factorio API, so it is unit-tested outside the game.
--
-- Measured against real solar panels (tests powerprobe/solar): output is full from dawn to dusk, falls
-- linearly between "dusk" and "evening", is zero between "evening" and "morning" and rises linearly
-- between "morning" and "dawn". Daytime 0 is noon. The parameters come from surface.daytime_parameters.
-- Note that LuaSurface.darkness is capped at 0.85, so it cannot be used to derive the output.

local S = {}

--- Fraction of full output at time of day `t` (0..1, 0 = noon). `p` = { dusk, evening, morning, dawn }.
function S.light(t, p)
  t = t % 1
  if t <= p.dusk or t >= p.dawn then return 1 end
  if t < p.evening then return (p.evening - t) / (p.evening - p.dusk) end
  if t <= p.morning then return 0 end
  return (t - p.morning) / (p.dawn - p.morning)
end

--- Exact mean of S.light over `span` days starting at `t0` (span may wrap past the end of the day).
-- The function is linear between its breakpoints, so each piece is evaluated at its midpoint.
function S.average(t0, span, p)
  if span <= 1e-12 then return S.light(t0, p) end
  local bps = { 0, p.dusk, p.evening, p.morning, p.dawn, 1 }
  local a, remaining, total = t0 % 1, span, 0
  local guard = 0
  while remaining > 1e-12 and guard < 64 do
    guard = guard + 1
    local nb = 1
    for _, b in ipairs(bps) do if b > a + 1e-12 then nb = b break end end
    local seg = math.min(nb - a, remaining)
    total = total + seg * S.light(a + seg / 2, p)
    remaining = remaining - seg
    a = (a + seg) % 1
  end
  return total / span
end

--- Output factor of one solar-type entity: coefficient (surface property / 100) times the performance
-- between night and day values for the mean light `light`.
function S.factor(coefficient, light, at_day, at_night)
  at_day, at_night = at_day or 1, at_night or 0
  return coefficient * (at_night + (at_day - at_night) * light)
end

return S
