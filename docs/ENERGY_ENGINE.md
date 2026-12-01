# Energy and heat design

Keep joules and watts dimensionally distinct, account for tick duration, native flow limits, availability and bounded buffers. Energy consumers cannot progress before energy is actually received. Fuel input, burnt results, efficiency, heat capacity, temperature, fluid state and emissions are explicit, with no synthetic energy from averaging. Any non-representable behaviour is rejected at compression time, with a message, rather than approximated.

## What is implemented (0.7.0)

A factory can carry its own power equipment next to its machines. Everything below was measured against real prototypes and real entities; the tests are named in each line.

| Equipment | Model | Test |
|---|---|---|
| Boiler (fuel item, fuel fluid, or heat) | A step: `steam = heat / (target - water temperature) / steam heat capacity`; burns `heat / efficiency / fuel value` per tick. The OUTPUT fluid's heat capacity is used (steam 200 J/K, so a vanilla boiler makes 60 steam/s from 1.8 MW). Water's own 2000 J/K does not enter. | `power` |
| Steam engine / turbine / gas turbine | A step with `joules` per craft: 1 tick at full power. Steam it needs is read from its prototype; it must come from a boiler inside the same factory (steam is internal). | `power` |
| Burner generator | Fuel per tick = max output / effectivity / fuel value. | unit only |
| Heat exchanger | A boiler step whose fuel is heat from the factory's heat port. | unit only |
| Solar panel (any mod, any surface) | Free energy: `per_tick x property / default_of_property x (night + (day - night) x light)`. The divisor is the property's default value (solar-power 100, Py's py-wind-speed 1), measured against a native Py turbine; a fixed 100 would make Py wind 100 times too weak. Light is the exact mean of the measured piecewise-linear curve over the update interval. | `solar`, unit |
| Wind turbines of other mods | Pyanodons wind turbines ARE solar-panel prototypes with a surface-property coefficient (`py-wind-speed`), so the same formula covers them. The factory reads the property once per update; Py changes it every 61 ticks, so a changing wind is sampled, not integrated (see limits). | `pypower` |
| Accumulator | Reserve capacity (`buffer_capacity`) and charge/discharge flow limit read from the prototype. | `solar`, unit |

Solar light was measured on real panels: 1000, 750, 500, 250, 0 J/tick at daytime 0.25, 0.30, 0.35, 0.40, 0.45 (and the mirror image at dawn), so the day is `dusk 0.25 -> evening 0.45 -> morning 0.55 -> dawn 0.75`.

## Order of energy use in each update

1. **Dry run.** The consumer levels are run once on a copy of the state with unlimited energy. The result is the energy the consumers can really use this update (ingredients, back-pressure and unfinished crafts all limit it). Generators never burn fuel for work that cannot happen.
2. Free sources (solar, wind) pay first.
3. The reserve (accumulators) pays next, within its flow limit.
4. Generator steps run at the share of full power that the remaining need asks for, rounding their craft count up. The surplus (under one craft per step) is kept in the reserve slack.
5. The grid pays the rest. Anything the grid cannot give slows every consumer equally (`satisfaction`).
6. Unused free or generated energy refills the reserve, up to its capacity; what does not fit is counted as lost, never exported to the grid.

7. **Storage only.** A plan with accumulators and no steps charges the reserve from the grid buffer (up to the accumulators' flow limit) when this update exported nothing; with power export on, the reserve instead serves what the grid asks. The energy taken from the grid is `result.stored` and is part of `energy_grid`. Covered by the `accumulators` scenario.

Conservation is exact, checked in unit tests over 60 mixed updates and in the `power` and `solar` scenarios:

`energy_grid + free + generated + reserve_before = energy_used + reserve_after + energy_lost`

The factory keeps a running ledger in `totals.energy` (`used`, `grid`, `free`, `generated`, `lost`).

## Verified numbers

- `power`: two gear assemblers (75 kW) on a boiler plus two steam engines. Generated = used = 5 115 000 J, grid 0, coal 1.35 (= 5.4 MJ at 4 MJ per coal, of which 0.285 MJ is steam still in the internal buffer), water in = steam made, both exact.
- `solar`: 4 panels over 600 ticks: 2 400 000 J at full light, 1 200 000 at daytime 0.35, 0 at night, 1 200 000 at `solar-power` 50. Accumulators charged by day and paid the assembler at night; the grid paid nothing.

## Limits (deliberate)

- Surplus is not exported to the outside electric network. The factory is a consumer, never a producer; outside it, nothing sees the generators.
- Energy stored in accumulators is lost when the factory is unpacked (like fluid in a mined machine); it is not turned back into items.
- Turbines need steam produced inside the same factory. A turbine fed from an outside steam pipe is rejected with a message.
- Generators that are electric-energy-interfaces (Py microwave, SUT and similar) are rejected: their output is scripted, not a prototype value.
- The accumulator capacity is not scaled by quality.
- The reserve slack is a bounded approximation: at most `2 x (chain + free)` joules, which absorbs whole-craft rounding.
- Generators scale with the output multiplier like machines do.
- The burner-generator efficiency model and heat-exchanger chain have unit tests but no in-game comparison yet.
- Solar depends on the real surface, so a factory placed on another surface is simulated with that surface's light.
- A surface property that changes within one update (Py wind moves every 61 ticks, the factory updates every 60) is read once per update, at the end. Over many updates this averages out, but a single update can be off by the change in that window. Solar light is integrated exactly; wind is not.
- The GUI section is exercised by the `gui` scenario (a `--run-test` player is teleported to the port, opens it, fills the form and presses Add / x / + / Unpack through the real click handler). It checks the panel's content and the plan, not how it looks on screen.
