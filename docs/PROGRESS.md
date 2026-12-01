# Progress and handoff

## 2026-11-30: discovery and initial research

Created independent T3 Code project `Hyper Factory` at `C:\Users\alvar\.t3\projects\hyper-factory`, with a Git repository. Parallel research covered similar mods, Py and Factorio APIs. Downloaded upstream Git sources for FP, Helmod, Magic Huts, Omnimatter and the official Py modules; revisions are in [SOURCES.md](../research/SOURCES.md). Checked planner interface implementation and Magic Huts helpers. Portal metadata was queried for versions and licenses. No third-party code was copied into the project.

Factorio and Lua commands are absent from PATH; two common Windows Factorio installation locations did not exist. This does not prove the game is absent elsewhere. No in-game PoC, benchmark, multiplayer test, release-source audit or comprehensive Py behavior audit has run. Do not mark any compatibility as supported. Super Factory has no source URL in portal metadata; downloadable archive and its exact implementation remain to inspect. Factorissimo 3 and Factory Modeller repositories were subsequently downloaded; both still need a detailed audit.

Next: locate a licensed Factorio 2.1 executable and mod set; pin versions and checksums. Run the six [critical PoCs](FACTORIO_API_LIMITATIONS.md), inspect upstream open issues with dates and source code, collect representative Py fixtures, complete matrix, then revisit ADR-001. Obtain product decisions in DECISIONS.md. Save all test evidence and resume from this file; preserve ignored research checkouts and all user data.

## 2026-11-30: isolated Factorio experiments

Located installed Factorio 2.1.25 build 88022 with Space Age, Factory Planner 2.1.22, Super Factory 1.0.2 and Py archives. Used isolated configurations, separate mod directories and new test data, not user saves. [Entity and spoilage](POC_ENTITY_SPOILAGE.md), [fluids](POC_FLUID.md), [electricity](POC_ENERGY.md) and [planner availability](POC_PLANNER.md) scenarios passed with the precise limited coverage in each report. Notably Factorio 2.1 removed the old `LuaEntity.fluidbox` API; runtime electric units and generation need further experiments. FP export of an actual plan remains untested.

Inspected the installed Super Factory 1.0.2 archive (SHA-256 `a71800119b6fa14dd22e6cc5ab285b735b230c99cc2f18661b586aa4af68c3d4`). It already reacts to research changes; its plan validation rejects spoilable ingredients and products. Portal metadata gives no source repository; GitHub repository and code searches did not identify one, so an upstream MR cannot yet be targeted. Search is not proof no repository exists. Continue investigation before proposing or publishing any change.

The user delegated product decisions: prefer native discrete mechanics and conservative accounting; use a bounded number of helper entities if necessary; reasonable construction costs should be configurable. Avoid prompting for ordinary choices. No full implementation or complete compatibility claim should precede the remaining gates in SPEC_FEASIBILITY.md.

User clarified that spoilage must be frozen inside the machine, retaining entry age when leaving; see ADR-005. Investigate actual implementation and test no freshening, duplication or loss.

Additional isolated experiments: [spoilage freeze](POC_SPOILAGE.md) held a stack at its entry age for 400 ticks and resumed aging afterwards; native merges average ages, so transfer semantics are critical. [Native laboratories](POC_RESEARCH_LAB.md) progressed real research with and without productivity modules, but were supplied artificial test energy. The [Py fixture](POC_PY.md) loaded 12,802 recipes with its pinned mod set; this establishes loading only. Its installed dependency `cargo-bays-and-unloaders` required Space Age disabled for that fixture, not necessarily every Py configuration.

Factory Planner source already includes research pseudo-recipes; inspect the exact installed release and an actual exported plan before designing a lab adapter. The user asked for a contribution to Super Factory, but the portal has no source URL and public repository/code searches found no target. Do not present an MR as created. An isolated branch or patch can be prepared after a safe implementation is validated.

A first [standalone Lua graph experiment](POC_ENGINE.md) passed scenario assertions for energy and material budgets, blocked outputs and seeded/unseeded cycles in Factorio. It is not a playable mod, does not resolve game recipes, and cannot establish native equivalence or performance. The freeze scenario was augmented with explicit assertions and rerun successfully.

A real Py TURD experiment demonstrated both machine recipe replacement and whole entity replacement, with repeated matching results; see [POC_TURD.md](POC_TURD.md). Static source inspection identified recipe-level module category restrictions and products excluded from productivity in Py numal recipes, plus machine-specific module category/effect rules. These require explicit validation against final runtime prototypes, not generic multipliers; see [compatibility matrix](PYANODONS_COMPATIBILITY.md).

Review found and fixed potential false-positive planner test runners: both now require Factorio's success marker and the expected scenario marker. The experimental engine rejects sparse or non-array process lists; its revised scenario passed. Runners for engine, energy, lab, fluids, entity and spoilage create fresh isolated paths, preserving prior artifacts. Planner fixtures were rerun successfully after the runner fix.

The [Py module fixture](POC_PY_MODULES.md) confirmed a real module-restricted numal recipe and ran one production cycle with returned containers. Power was injected, and no statistical or compressed-machine result is claimed. [Factory Planner real exports](POC_PLANNER_REAL.md) now cover simple and vanilla module/beacon plans, but not a Py plan; tests use an injected setup helper in an isolated copy and the public export API.

A [save/load test](POC_TURD_PERSISTENCE.md) confirmed two specific TURD selections, recipe change and hidden beacon module survive loading in a new process. [A strict FP adapter experiment](POC_FP_ADAPTER.md) parses a narrow vanilla export and rejects several unsupported fields, but must never drive production or costs yet. [Energy units](POC_ENERGY_UNITS.md) were measured in joules per tick; observed runtime flow limits did not constrain a network as expected and remain unresolved. Py module and spoilage scenarios were strengthened after review and rerun successfully.

Follow-up energy experiments [POC_ENERGY_FLOW.md](POC_ENERGY_FLOW.md) reproduced the flow-limit discrepancy across mode changes, reconnection, later entity creation and zero limits; cause remains unknown. Do not rely on these runtime setters alone for conservation. The Factorio Planner adapter is only an experimental extractor and does not authorize or implement production. The user explicitly prioritizes Py module restrictions and special behavior; all unsupported cases must be rejected rather than estimated silently.

A [real Py plan export](POC_FP_PY.md) with numal-mk02 and its biological module passed assertions. Its planner line exposes expected net rates, not product probabilities or native gross ingredients: the engine must resolve recipe and module prototypes and cannot execute the exported net flow as if it were a discrete recipe. This is a central compiler constraint, not evidence that the PoC adapter handles Py.

The [prototype resolver PoC](POC_RECIPE_RESOLVER.md) retrieved a real Py numal recipe, gross ingredients, product probabilities, productivity exemptions, machine effect receiver and biological module effects from runtime prototypes; it remains a narrow descriptor and cannot execute recipes. A [real-inventory spoilage boundary test](POC_SPOILAGE_BOUNDARY.md) passed for whole script transfers with one and five ticks remaining; native inserter ordering and general safety are still unproven.

A [native inserter spoilage experiment](POC_SPOILAGE_INSERTERS.md) verified that an item can expire in an inserter hand before entering the frozen inventory; the freeze starts only inside. A second item preserved its age during the observed holding tick and resumed aging after exit, with an asserted count of one throughout. Longer holding, real machine transfers, mixed stacks, multiplayer and performance remain unverified.

A [vertical accounting demonstration](POC_VERTICAL_SLICE.md) passed isolated in-game tests for machine deposit, real network buffer debit, material shortage and blocked output, for one hardcoded vanilla chain. It is not installable: escrow return and lifecycle are missing, and its instantaneous fixed energy charge and pre-fed native baseline do not prove energy or timing equivalence. No Py gameplay support follows from this experiment.

Follow-up experiments: [equipment escrow](POC_ESCROW.md) preserves two normal machines across a blocked return and allows retry without duplication in one callback; it does not yet implement save/load or removal lifecycle. [A native sequential energy chain](POC_ENERGY_CHAIN.md) now asserts 160 kJ / 120 ticks with continuous supply and approximately 161.4 kJ / 180 ticks with the tested blackout, plus 5 kJ idle per 60 ticks. The fixed-charge demonstration is not equivalent. Independent reviews identified and corrected a misleading escrow persistence comment and strengthened numerical assertions.

[Escrow save/load](POC_ESCROW_SAVE.md) now passes through a real server save and a new loading process: 2 machines kept, blocked return refused, release exact, no duplicate. [Timed chain](POC_TIMED_CHAIN.md): per-tick energy-gated model matches native in 240 ticks and 160 kJ with full power; with a 60-tick blackout native takes 300 ticks and â‰ˆ161.4 kJ versus the model's 299 ticks and 160 kJ. Brownout parity needs native buffer modeling or a conservative, documented bound.

[Py module census](PY_MODULE_CENSUS.md): all 12,802 recipes, 772 machines and 327 modules in 57 categories, dumped from the running game. 1,278 recipes need a module to run at all (base speed effect -1). 2,054 use Py-only module categories, 2,012 have productivity-excluded outputs, 3,485 are probabilistic and 910 are script-unlocked. Only 2,210 recipes allow productivity. No module-required recipe lacks an eligible module, and no recipe raises on-crafted events. Factorio 2.1 renamed `category` to `categories` and uses `independent_probability`; both were caught and fixed during the census (ADR-006).

The user proposed partial multi-step progress: run the steps whose inputs are present, keep intermediates buffered for later, and advance independent lines in parallel. It is recorded as ADR-007 and in SIMULATION_ENGINE.md, with whole crafts only, bounded buffers with back-pressure, deterministic proportional allocation for shared inputs, escrowed intermediates and event-driven sleeping. Next: implement it in the engine PoC with conservation and determinism tests, then fixtures per census flag (module-derived speed, productivity exclusion), and a Space Age census for spoilage and quality.

## 2026-11-30 â€” playable 0.1.0

- `mod/hyper-factory/` is a playable mod.
  - Research, frame item, compressor selection tool, 5x5 factory with 16 linked-container ports, step engine (ADR-007), escrow, mine/replace with state in item tags, unpack, GUI panel, settings, pollution and statistics.
- Unit tests: 17 engine tests pass, `tests/engine_spec.lua`. One of them covers a long craft that needs more energy than one update brings; that bug was found by the Py test and fixed.
- In-game vanilla test passes. The compressed chain made 60 belts versus 58 native over 1,200 ticks, with exact ledgers through real inserters. The 10 % surcharge plus filling the gear buffer explains 15.8 MJ versus 12.2 MJ native.
- In-game Py test passes:
  - rc-mk01 without its numal module is rejected;
  - with the module it compiles at the live speed 0.5;
  - it crafts numal-mk02 (60 s per craft) twice in 142 s and returns barrels, cages and 50 % numal;
  - every ledger is exact.
- Benchmark measured; see PERFORMANCE_STRATEGY.md.
- Not supported yet: fluids (the main blocker for real Py chains), fuel machines, quality, spoilage, drills, labs, circuit network, Factory Planner import, blueprint configuration.
- Draft for the Super Factory discussion: SUPER_FACTORY_DISCUSSION.md. Posting needs the owner's portal login.

## 2026-12-01: 0.2.0, fluids, fuel, blueprints, spoilage

- **Fluids.** One pipe port per fluid, laid out from the plan and marked with the fluid's icon.
  - Reads and writes go through the port's fluid segment, so the connected pipe network is the buffer.
  - The temperature range is checked per fluid. A fluid produced at a temperature its consumers reject gets its own key and output port.
  - Test `fluids`: sulfur â†’ sulfuric acid, with exact ledgers and output back-pressure (1,100 in the pipes, 100 waiting).
- **Burner machines.** They burn the fuel they had when compressed, in fractional units per craft, with a whole-item credit. The burnt result is a product, and pollution is counted per craft.
  - An idle furnace uses `previous_recipe`.
  - Test `burner`: 37 plates in 60 s from 2 stone furnaces; 2.93 coal burned and 3 taken.
- **Blueprints.** They carry the plan and a list of needed machines, never the machines. The factory waits for the machines in its input port, then moves them into escrow. A mined factory keeps the missing list, so no machines can be duplicated.
  - Test `blueprint` passes.
- **Spoilage.** Spoilable recipes are allowed. Items do not age in the internal buffers (owner's rule). Items leaving machines or ports keep their `spoil_percent`.
  - Test `saspoil` (Space Age biochamber, spoilable fuel) passes; the moved mash keeps 0.400.
- **Py coverage test `pycompile`.**
  - Compiles: 5,209 of 6,937 visible recipes (75.1 %).
  - Not measured: 1,485 furnace recipes, because a script cannot set a furnace's recipe.
  - Remaining rejections: 98 heat or fluid-fuel machines, 1 with correlated outputs, and 48 where the machine refuses the recipe (probably a test artifact).
- **Still not supported:** heat or fluid-fuel machines, quality, drills, labs, circuit network, Factory Planner import.

## 2026-12-01: fluid-fuel and void-energy machines

- **Fluid fuel.** The compiler finds the fuel fluid: the fuel box filter, or a held fuel fluid that is not a recipe ingredient. It costs `usage × (1 + consumption) / effectivity × surcharge / rate / J per unit` per craft. J per unit is the fuel value, or `(T − default) × heat capacity` for heat-carrying fluids. The fuel fluid gets its own input port and pollution is counted per craft.
- **Fluid stash.** One Py glassworks craft burns 1,222 natural gas, more than a port segment holds (1,100 in the test), so the first version never crafted. Each fluid input now pulls into a bounded stash: two crafts plus two updates of demand. Stashed fluid is lost on unpack.
- **Void energy.** Machines with free energy need no power.
- **Tests (all pass):** unit (17), vanilla, fluids, burner, blueprint, saspoil, py, and the new `pyfluidfuel` (anti-reflex-glass: 3 crafts, 1,222.2 gas per craft, exact).
- **Py coverage `pycompile`:** 5,307 of 6,937 compile (76.5 %; 99.1 % of the 5,356 the test reaches). Not measured: 1,485 furnace recipes and 96 with no buildable machine. Rejected: 48 where the machine refuses the recipe (test artifact) and 1 with correlated outputs. Heat-pipe machines are still rejected by the compiler but none was reached by this test.
- **Still not supported:** heat-pipe machines, quality, drills, labs, circuit network, Factory Planner import.

## 2026-12-01: full Py coverage measurement

`pycompile` now reaches every recipe a player can build a machine for:
- **Furnaces.** A script cannot set a furnace's recipe, so 1,485 furnace recipes were never measured. Furnaces are now placed on a grid, filled with their ingredients and powered directly for 120 ticks, so they pick the recipe themselves; then they are compressed. Py barrel machines need the fluid before they accept the barrel.
- **"Machine refuses recipe" (48) was a test artifact.** The test took the alphabetically first machine of the category, such as the vanilla chemical plant or centrifuge, which has too few fluid boxes for some Py recipes. It now tries every machine of the category. Modules go in after the recipe, because Py creature modules depend on it.
- **Result:** 6,839 of 6,937 visible Py recipes compile (98.6 %).
  - 96 are Py mega-farm recipes; the mega-farm is a rocket silo, not supported.
  - 1 has correlated outputs (`uranium-seperation`).
  - 1 furnace picks another recipe from the same ingredients (test limit).

## 2026-12-01: 0.4.0, quality, heat, shared rolls, save/load

- **Quality.** Recipes of any quality take ingredients of that quality. Products split by quality with the expected spread: one level up with chance effect Ã— `next_probability`, then each further level with the reached quality's `chain_probability`, capped at the force's unlocked qualities. Factories with quality effects recompile when research finishes. Negative effects count as 0, the default machine limit.
  - Test `saquality`: factory spread exact over whole crafts (108/10/1 against 108.0/10.8/1.2). The formula was checked against 20 native machines over 71,980 gears: 9.95 % upgraded against 10 % (0.5 sigma), 10.2 % chained against 10 % (0.6 sigma). Two shorter runs first showed the chain at 12.9 % and 13.9 %; the long run showed that was noise.
- **Heat machines.** Py's electric furnace runs on heat. Factories with heat machines get a heat port (a heat interface, 10 MJ per degree) that heat pipes connect to; heat is an ingredient in joules per craft, taken above the hottest minimum working temperature.
  - Test `pyheat`: 33 crafts of aluminium-plate-1 at full speed, 8.25 MJ per craft (10 MW Ã— 1.1 surcharge Ã· 1.333 crafts/s), port held at 999 degrees.
- **Shared-probability outputs.** Each output's expected value is independent probability Ã— (max âˆ’ min). Py `uranium-seperation` now compiles.
- **Save and load.** `tests/run_saveload.py` runs the fluid chain on an isolated headless server, saves at tick 900, and loads it in a new process: crafts 12 before the save, 24 after 900 more ticks, every ledger exact, the fluid stash kept.
- **Py coverage:** 6,840 of 6,937 (98.6 %). Left out: 96 mega-farm recipes (a rocket silo that grows ore for harvesters) and 1 furnace test limit.
- **Decided not to compress:** mining drills (they depend on the ore under them), labs (they work on the force's current research, and they cost little UPS), rocket silos.

## 2026-12-01: 0.5.0 and 0.6.0, Factory Planner import, output multiplier

- **Import from Factory Planner** (shortcut or `/hf-import-fp`). Factory Planner's export lists each line's recipe, machine and count, modules, fuel and beacons, but not the real speed, productivity or energy (Py hidden TURD beacons, research). So each line is built once on a hidden surface, compiled from the live machine like a compressed one (ADR-006), and scaled to Factory Planner's machine count rounded up. Furnaces are filled and pick their recipe by smelting. The result works like a blueprint: a plan plus the machines, modules and beacons it needs. Nothing from the hidden surface reaches the factory.
  - Lines with 0 machines in Factory Planner are skipped, and the player is told which. Factory Planner 2.1.22 leaves some Py glassworks lines at 0 machines (anti-reflex-glass, crude-mirror, crude-mirror-2) even with natural gas as fuel; the cause is in Factory Planner's solver and was not investigated further.
  - Test `fpvanilla`: gears in assembling machines 2 with speed modules and two beacons each, plus coal stone furnaces. Speed 1.6864 per machine, equal to a native machine; Factory Planner's rate agrees; it needs exactly 2 machines, 12 speed modules, 4 beacons and 32 furnaces; placed and fed, it made 100 gears.
  - Test `pyfp`, three lines in one run: breeder with creature module (speed equal to a native machine with Py hidden beacons), glassworks burning natural gas (15 machines), heat electric furnace (heat per tick equals machine energy).
- **Faster tests.** `tests/run_all.py` runs the suite in parallel (Py runs limited to 2 at once for memory); in-game tests check several points per run.
- **Output multiplier.** Each factory has a target multiplier (1 to 1000) and runs at the largest one its escrow pays for: extra machines, modules and beacons are taken from the input port, surplus goes to the output port. This replaces the blueprint "needs" list: a blueprint factory is simply at x0 until its machines arrive. Test `multiplier`: 15 gears per 600 ticks at x1, 45 at x3 (ratio 3.000), power x3, surplus returned at x2.
- **Circuit wires on item ports.** Ports send their contents like a chest (checked in `multiplier`: 398 plates and 7 copper, equal to the inventories). Fluid ports are pipes and take no wires; a tank or pump on the pipe reads them.
