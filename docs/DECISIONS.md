# Decision record

## ADR-001: Independent engine, provisional (2026-11-30)

Choose a new engine and adapter boundaries for the initial PoCs, rather than a Super Factory fork. Super Factory is an important comparator, but its own documented exclusions include probabilistic outputs, spoilage, generation and Py beacon constraints that overlap with core requirements. A fork may be reconsidered after inspecting the exact release and measuring its architecture. MIT licenses may permit reuse under conditions, but compatibility and maintenance require a file-level review; no third-party implementation has been copied. Py portal licenses are restrictive and do not establish permission to redistribute derivative source. Performance superiority remains unproven.

## ADR-002: Fail closed (2026-11-30)

Unknown recipes, scripted behaviors, metadata or source schema must produce actionable unsupported errors rather than approximate silently. Any intentional approximate mode needs explicit product policy and clearly scoped disclosure.

## ADR-003: Validate before full implementation (2026-11-30)

Fixed prototype ports, actual energy accounting, fluid temperature, planner export fidelity and deterministic persistence are gates. Pure modeling alone cannot establish Factorio runtime behavior.

## Pending product decisions

- Exact versus explicitly opt-in statistical equivalence for random outputs and update interval / observable latency.
- Whether a single visible building with a bounded number of hidden/native port and power helpers satisfies the goal.
- Construction escrow, return of original components on edit/removal and default compression surcharge.
- Initial release boundary: supported Py versions, Space Age and quality/spoilage settings, selection versus planner import priority.
- Resource contention fairness, circuit controls, and handling existing factory contents when reconfiguring.

## ADR-004: User delegated ordinary product choices (2026-11-30)

Prefer discrete native behavior over undisclosed averages; permit bounded helper entities where the game requires them, with entity counts measured; default to conservative resource and construction accounting with configurable surcharge. These are working choices, not claims that the APIs can reproduce all mechanics.

## ADR-005: Freeze spoilage inside the compressed machine (2026-11-30)

The user explicitly chooses to freeze item spoilage while items reside in the machine. Preserve each stack's age at entry, and resume aging from that age on exit; do not renew freshness or alter outside items. This intentionally differs from native time passage while stored. Validate actual Factorio behavior, stack merging, blueprint/removal, save/load, determinism and cost before supporting it. If an API cannot implement this safely, reject the case rather than silently lose or duplicate items. This decision does not waive conservation or the other feasibility gates.

## ADR-006: Runtime census is the Py acceptance gate (2026-11-30)

The user explicitly asked that no Py recipe that depends on modules or other special mechanics be missed. Instead of sampled fixtures, a [census](PY_MODULE_CENSUS.md) of all final runtime prototypes classifies every recipe by mechanic. The compiler rejects any flagged mechanic until a native-versus-compressed fixture for it passes. The census is rerun and diffed on every Py, setting or DLC change. Module speed, eligibility and productivity are computed from the final prototypes (effect receiver, recipe and machine categories, allowed effects), never from fixed tables.

## ADR-007: Partial progress per step, independent lines in parallel (2026-11-30)

Proposed by the user. A compressed factory is not all-or-nothing. Each step of the chain is its own process with its own input and output buffers. When inputs arrive for only part of the chain, the steps that can run do run, and their intermediates stay stored in the next step's input buffer for later. Independent production lines (no shared buffer) advance in parallel within the same update; lines that compete for one shared input get a deterministic allocation (proportional to demand, with a fixed tie-break order), never "first in array wins".

Constraints, so this does not create free items:
- Only whole crafts are consumed and produced. A craft's progress is kept per step, as in native machines, and resumes when inputs return. No partial ingredient credit.
- Every internal buffer has a bound derived from the original machines (native machines stop accepting inputs at a limited multiple of the recipe). When a downstream buffer is full, the upstream step stops: back-pressure, as on a belt.
- Stored intermediates belong to the factory's escrow. Removing or editing the factory returns them like machines and modules. Spoilable ones stay frozen (ADR-005).
- The engine skips steps whose inputs did not change, and wakes them when a buffer changes (event-driven), so stored partial work costs no UPS while idle.

## ADR-008: Power equipment lives inside the factory; generators burn only what is needed (2026-12-01)

Factory Planner cannot express renewable generation, and a boiler is useless without the turbine that spends its steam, so generation is part of the compressed chain rather than a separate feature.

- Boilers, turbines, burner generators, heat exchangers, solar panels (any mod's, including Pyanodons wind turbines, which are solar-panel prototypes) and accumulators are compressed with the machines and modelled from their prototype values.
- Generators are engine steps that run **before** the consumers and burn fuel only for energy the consumers will really use. A dry run on a cloned state decides that, so a factory starved of ingredients does not waste fuel. The alternative (generate at full power, store or discard the rest) would burn coal for nothing and break the native comparison.
- Energy order is free sources, reserve, generators, grid. Free and cheap energy is spent first, the grid is the last resort.
- Whole crafts only (ADR-007): generator craft counts round up, and the surplus (under one craft per step) goes to a bounded slack reserve. Rounding down would make the grid pay a few joules each update for nothing.
- Surplus is never exported. Exporting needs a native electric-network peer and a validated flow model; until then the factory only consumes. Unused energy beyond the reserve is counted as lost, so conservation stays exact.
- Entities whose output is scripted (electric-energy-interface generators) are rejected, not approximated.
- Rejected: modelling the whole thing as one averaged efficiency number. It hides the steam buffer, water use and rounding, and cannot be compared against native entities.

## ADR-009: Plan library and empty buildings, as in Super Factory (2026-12-01)

The owner compared the windows with the original Super Factory and chose its workflow: plans live in a library and are bound to empty buildings; packed items that carry a plan go away.

- Plans are per force. A building keeps its own copy of the plan plus a reference (id, version), so editing or deleting a library plan never stops a running building; editing makes a new version and the building offers the update.
- Three sizes, small, medium and large, differing only in fluid ports (6, 8, 12 each way). The library recommends the smallest that fits. The small building keeps the 0.7 port tiles so placed factories do not move their ports.
- Simulation stays continuous and exact (no fixed cycles); the window shows copies running and live power instead of a cycle bar.
- Modules stay per machine and exact: Pyanodons creature modules are mandatory and differ per line. Building-level module slots were not added because they would stack on top of the per-machine effects; this can be revisited if the owner wants them.
- Backward compatibility: packed items and factories from older saves still work, and their plans are added to the library on load.

## ADR-010: Research and Pyanodons TURD apply to existing plans (2026-12-01)

The owner wants Super Factory's features working under Pyanodons, research included. Super Factory reacts to research and TURD changes by invalidating the plan and asking for a reimport (`plan.lua` `Plan.revalidate`, `py-technology.lua`). Hyper Factory updates the plan instead, because it knows each machine's own effects.

- Each plan line now stores its machine name, the machine's own module effects (`LuaEntity.effects`: modules, beacons, base effect, TURD hidden beacon) and the TURD effects that were in them. When a plan is built for a force, the line's speed, energy, pollution, productivity and quality effect are recomputed from those plus the force's current recipe productivity (or mining productivity), and the TURD effects published now.
- Measured: `LuaEntity.productivity_bonus` of a crafting machine does not include the recipe's researched bonus; the game adds it on top (37 native crafts with 30 % researched gave 48 gears). Before this change, plans ignored recipe productivity research entirely.
- TURD state comes from Pyanodons' `fp-integration-pyalienlife` interface (module effects, recipe and machine substitutions), the same source Super Factory and Factory Planner use. A TURD choice raises no event, so the state is stored per force and polled every 300 ticks, and on research events; factories of a force whose state changed are recompiled (running state and buffers stay).
- A TURD recipe replacement makes lines of assembling machines that can make the new recipe run it, as Pyanodons does to placed machines. A machine replacement scales speed and energy by the replacement's prototype; the escrow keeps the original machine items.
- Speed, consumption and pollution effects use the game's 20 % floor. Lines made before 0.9 have no stored effects and keep their numbers.
- Super Factory has no labs, reactors or power export; Hyper Factory's power equipment (ADR-008) already goes further. Its construction requests are matched with an item request proxy on the input port.

## ADR-011: Power export to the grid, per building, off by default (2026-12-01)

The owner asked for the surplus of a factory's power equipment to reach the grid.

- The building only consumes (a `secondary-input` interface), so each exporting factory gets a hidden `secondary-output` interface with the building's footprint, so the same poles reach it.
- Its buffer holds at most one update of the factory's power: generators and accumulators at full flow plus what free sources made in that update. The room the grid emptied since the last update is the export demand of the next one. Free surplus goes to the grid first, then to the accumulators; accumulators discharge into it within their flow limit; generators run for what the grid took, no more. What has no room is lost, as before.
- Off by default per building, so factories that did not ask for it keep their exact ledgers, and a factory never feeds its own building's buffer by surprise.
- The game does not let a script set an interface's output flow limit, so the grid can take the whole buffer in one tick; it takes only what its consumers use, so this does not waste energy.
- Measured with real entities (`export`, `pyexport` tests): two radars at 600 kW run on a compressed boiler and steam engine, the network statistics show the factory supplying exactly what they use, and the coal burned matches the electricity exported plus the steam left in the internal buffer (over 1800 ticks: 9 coal, 36 MJ = 18 MJ exported + 18 MJ of steam still buffered; the buffer is bounded). A Py wind turbine (6 MW of wind) fed the same radars. Turning export off stops them.

## ADR-012: Two inventories, the input a requester chest with fixed slots (2026-12-02)

The owner wanted one input and one output (not a thousand chests), the original's slot filters, and robots filling the input with a single logistic request.

- The building has two item entities: the input (whole footprint minus the east column) and the output (the east column). Fluid and heat ports stay separate and take selection priority; the building itself has the highest selection priority among item parts, so it can be mined and clicked.
- The input is a `logistic-container` in requester mode (`hyper-factory-in-req-<n>`, 48 slots, `with_filters_and_bar`). A linked container cannot take logistic requests. The output stays a linked container with filters and bar.
- `request_equipment` keeps one logistic section and the slot filters in step with the plan: missing machines (request = what is missing), then the items the machines consume (request = 2 stacks). Item i owns the next filtered slots; ingredients get the spare slots up to 20 stacks; the bar closes everything after them but five spare slots (renewable equipment and boilers still fit). With more items than slots it asks one stack each and leaves the slots unfiltered. It reapplies only when the list changes.
- Saves with the old linked input: on configuration change `relayout` creates the requester and moves the old input's items into it (overflow is spilled). Not yet tried on a real old save.
- The old construction-robot request proxy is gone; logistic robots deliver from provider chests.
- Product limits (`f.buffer`) cap an item by what the output holds plus what waits to leave; for an item also used inside, `compiled.cap_out` limits only the surplus. The final product (`f.final`) is never limited. A step whose product has no room does not start, so it consumes nothing (back-pressure, ADR-007).
- Renewable power equipment put in the input is registered automatically (`F.auto_renewables`); steam equipment keeps the form (the owner's choice).
- A plan with accumulators only charges them from the grid (`E.update`, `result.stored`) when it is not exporting that update; the building's buffer grows by the accumulators' charge flow.
