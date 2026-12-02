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

## 2026-12-01: 0.7.0, power equipment (boilers, turbines, solar, accumulators)

Factory Planner has no way to say "this line is powered by a boiler and turbines" or "by solar panels", so the factory itself now carries generation. See [ENERGY_ENGINE.md](ENERGY_ENGINE.md) and ADR-008.
- **Engine.** Generator steps run before the consumers; a dry run decides how much to generate; free sources, then the reserve, then generators, then the grid. Exact energy conservation (unit-tested over 60 mixed updates).
- **Compiler and factory.** Boilers, steam engines and turbines, gas turbines, burner generators, heat exchangers, solar panels, accumulators are collected when an area is compressed (the compressor tool and `compress_area` accept them). `add_power` and `remove_power` (also in the GUI, section "Power equipment") change an existing factory; the escrow is updated, items are taken from the player's inventory, and the port layout is rebuilt without dropping the linked inventory.
- **Measured, not assumed.** Solar light curve on real panels; a vanilla boiler makes 60 steam/s from 1.8 MW using the OUTPUT fluid's heat capacity (my first version used water's and was 10x off; the `power` scenario caught it); item fuel categories are an array on the item and a set on the burner.
- **Bugs the in-game tests caught** (none were visible in the unit tests): the boiler heat-capacity error above; item fuel categories read with the wrong key; whole-craft rounding made the grid pay a few joules every update (fixed by rounding generator crafts up); `F.add_power` and `F.remove_power` called `require` at run time, which Factorio forbids (it only worked because the test passed no player, so it would have crashed for a real player); equipment removed from a plan stayed trapped in escrow because `sync_equipment` only returns surplus of items the plan still uses.
- **Tests:** `power` (boiler + 2 steam engines vs constants of the game: coal 4 MJ, steam 30 kJ), `solar` (full, half, no light, altered `solar-power`; accumulators day and night), `addpower` (add solar, add boiler and engines which creates a water port, remove solar and get the panels back), `pypower` (a Py `hawt-turbine-mk01` against a native one at night with the wind fixed), 13 new unit tests. The suite is now 20 tests (with `gui`, below).
- **Not done yet:** a native burner-generator comparison, a native heat-exchanger comparison, blueprint and save/load of a factory with `plan.power` in-game, and a visual check of the GUI (layout, looks).
- **GUI test:** scenario `gui`. A `--run-test` game has `game.players[1]` with a character, so the scenario teleports it to the input port, sets `player.opened`, reads the panel's elements and clicks Add / x / mult + / Unpack through a `gui_click` remote hook (`script.raise_event` cannot raise `on_gui_click`; the hook calls the real handler). It covers add with no choice, solar panels (items leave the player), remove, boiler with coal fuel, a bad count, multiplier and unpack.

## 2026-12-01: look and feel (still 0.7.0)

- **Art and recipe of Super Factory's small building** (MIT, license and credit in `mod/hyper-factory/LICENSE-super-factory.txt` and the README). The frame costs one wooden chest (iron chest or plates if missing), 10 s, and needs no research: the technology is gone, so are the "Research Hyper Factory first" checks and the shortcut locks. Only the small tier is used: this factory has one size (5x5) and the original has three (8, 12, 16).
- **Ports are arrows, not chests.** Flat plates drawn by `tools/make_port_sprites.py`: green for inputs (west and north edges), orange for outputs (east and south edges), pointing into or out of the building. East and south arrows need two prototypes per kind (`hyper-factory-input-port-south`, `hyper-factory-output-port-south`); only the arrow differs and ports are tracked by owner, not by name. The building art is on a lower render layer, otherwise it hides the north and west rows.
- **Clicking the building opens it** (custom input linked to the game's `open-gui` control, opens the input port so the panel shows). Scripts cannot raise custom inputs, so the `gui` scenario calls the same function through the `open_building` remote; that proves the logic, not the engine's click binding.
- **Screenshots from a real window:** `python tests/run_screenshot.py` (scenario `guishot`, needs Steam running; headless `--run-test` cannot render). Not in the suite.

## 2026-12-01: mining drills, hand-made lines, pause and management center (still 0.7.0)

- **Mining drills** compile like machines (`C.drill_step`): a step carries `mining = resource` and a pseudo recipe built from the resource prototype (`C.mining_recipe`, `C.step_recipe`). The deposit is inexhaustible; infinite resources and drills that need a fluid they lack are refused. Live drills are compressed with their `mining_target`, effects and fuel; burner drills burn the fuel from the input port.
- **Configuring by hand** without Factory Planner or built machines: `C.add_lines`/`C.remove_line` and `F.add_lines`/`F.remove_line`, from the panel's Lines tab. Crafting machines and furnaces use the prototype speed (no modules); this path covers electric and burner machines.
- **Pause** (`F.set_paused`, Shift + P) and the **management center** (`scripts/management.lua`, Ctrl + Shift + F). The panel has Overview/Lines/Power/Stock tabs.
- Factory Planner `impostor-*` lines are skipped with a note instead of failing the whole import.
- Port sprites are invisible: the building keeps the original block look.
- Tests: `mining` (empty frame to burner drills on coal with an exact fuel ledger, a compressed live drill, pause, management center, line removal) and `lines` (the panel form); `gui` adjusted for the tabs.

## 2026-12-01: 0.8.0, plan library and three building sizes

The owner compared the windows with the original Super Factory and chose its model (ADR-009).
- **Plan library** (`scripts/library.lua`, one per force in `storage.libraries`). Plans come from the plan maker (the former compressor: select saves and picks the machines up with `player.mine_entity`, alt-select only saves), Factory Planner imports (named after the FP factory) and "New empty plan". Rename, copy, delete; edits (lines, power) make a new version, the last 10 are kept. Buildings hold their own copy and a `plan_ref = { id, n }`, and offer "Update to vN".
- **Empty buildings and binding** (`F.bind`, `F.unbind`, `F.take_equipment`). Bind takes the machines from the player and the input port; rebinding keeps the machines the new plan uses and hands back the rest and the buffered items. Mining returns an empty building item plus machines and buffers; the plan stays in the library. No frame cost any more (the `require-frame` setting is gone).
- **Three sizes** (`scripts/sizes.lua`): small 5x5 (6 fluid inputs and 6 outputs, port tiles unchanged from 0.7), medium 7x7 (8) and large 9x9 (12), costing a wooden, iron or steel chest. Bigger layouts are generated: fluid tiles from the middle of the edges outwards, the heat port at (-h, -1). The library shows the smallest size each plan fits; a building refuses plans with more fluids than it has ports.
- **Windows.** The building window shows the plan card (change, update, unbind; an empty building lists the plans that fit with Bind buttons), status, multiplier, copies-running and live-power cards, tabs All/Products/Ingredients/Equipment (now with each line's machines and modules)/Power, and "Insert equipment from inventory". The overview (`scripts/management.lua`) has a Factories tab (search, state filter, observed output against plan, locate, open, pause shown) and a Plan library tab (search, details, forms). Lines and power are no longer edited on a building.
- **Per-line modules** are recorded on compiled steps (`step.modules`) for display. No factory-level module slots: they would stack on top of the exact per-machine modules.
- Compatibility: packed items and placed factories from older saves still work; their plans are added to the library on load. The remote `compress_area`/`place` keep working for tests.
- Tests: `gui` (save a plan, bind, multiplier, insert from inventory, rename, new version and update, copy and delete, unbind, medium and large ports, mining) and `lines` (a plan by hand in the library, then bound) rewritten; `mining` adjusted.

## 2026-12-01: 0.9.0, research and Pyanodons TURD in placed factories, robot delivery

The owner asked for Super Factory's features working under Pyanodons, research included (ADR-010).
- **Research reaches placed factories.** Plan lines keep their machine's own effects (`fx`) and the TURD effects inside them (`turd`); `C.effective` rebuilds speed, energy, pollution, productivity and quality effect for the force as it is now. `on_research_finished`, `on_research_reversed` and `on_technology_effects_reset` recompile the force's factories. Found on the way: `LuaEntity.productivity_bonus` excludes the recipe's researched bonus, so plans used to ignore recipe productivity research.
- **Pyanodons TURD** (`scripts/pytech.lua`): module effects, recipe replacements and machine replacements are read from `fp-integration-pyalienlife`, stored per force and polled every 300 ticks, since a TURD choice raises no event.
- **Robot delivery**: an item request proxy on the input port asks construction robots for missing equipment (`request_equipment` in `factory.lua`).
- Tests: `research` (recipe productivity and mining productivity researched and reversed after placement, plus a native measurement: 37 crafts gave 48 gears with 30 %), `pyresearch` (a Py moondrop greenhouse with its module: a TURD upgrade chosen after placement doubles the native speed, 0.5 to 1.0, and the factory follows), `robots` (two assembling machines delivered by robots from a storage chest).

## 2026-12-01: 0.10.0, power export

- **Export surplus power to the grid**, a per-building toggle in the Power tab (ADR-011): a hidden `secondary-output` interface per exporting building; the engine sends free surplus, accumulator discharge and on-demand generator output to it, up to the room the grid emptied (`snapshot.export_room`, `result.exported`); the ledger gains `exported`.
- Tests with real entities: `export` (compressed boiler and steam engine powering two real radars, network statistics and coal ledger; off stops them) and `pyexport` (a compressed Py wind turbine powering them).

## 0.10.1

- Import from Factory Planner from the building window: a button next to the plan picker. When the import ends, the window comes back with the new plan ready to bind. Covered by `fpvanilla` (the real click handler, the window returns, both plans offered).

- The library's 'Add a line' and 'Add power equipment' forms explain themselves: a title above each field, a one-line how-to, and recipe, ore and fuel switched on only when the chosen machine uses them (recipes and fuels filtered to that machine). Covered by `lines`.


- Recipes for a hand-made line are picked from a list like Factory Planner's: only the recipes the chosen machine can make and the force has researched, with a 'Show not researched' box. Covered by `lines`.

- Fixed-output generators made of an electric energy interface (KS Power's wind turbine and similar) count as power equipment: their data-stage production is read in data-final-fixes and passed as mod-data, since the runtime prototype only reports the output limit. Interfaces that also consume or that a script drives are refused. Covered by `fixedgen`.

- Factory Planner mining lines (`impostor-<ore>`) are no longer dropped: the importer places a resource patch under the drill on the hidden surface and measures it like any other line. Covered by `fpmining`.

- Every plan line in the library is edited in place: type a count and press Enter, or use -, + and x. Machines, modules and the line's own beacons follow; a line in a plan whose beacons were captured together cannot be resized. Covered by `lines` and `fpvanilla`.

- Building window like the original's: centered window with title bar, status and metric cards, tabs, and rates per tick, second or minute. Power shows only when the plan has power equipment. Covered by `gui`, `lines`.

- Two item inventories (input and output) with the slot filters and bar; "Insert from inventory" moves missing machines, ingredients and fuel. Covered by `buffer`, `gui`.

- Byproduct limits and the final product, also for items the factory uses inside. Covered by `buffer`.

- Renewable power equipment is registered by itself; a plan of accumulators only stores grid energy. Covered by `autopower`, `accumulators`.

- The input is a requester chest with fixed filtered slots and one logistic request section; old inputs migrate. Covered by `requests`, `robots`.

- The building can be mined and clicked again (selection priority); mining no longer fails on fractional buffered items.

- Fixed in the GUI: unique element names for the limit and star buttons (`burnloop` opened the window with several byproducts).

### Offshore pumps (unreleased, after 0.10.1)
- Offshore pumps were missing everywhere: Factory Planner's `impostor-<fluid>-pumped` / `-tile` lines were skipped in imports, and pumps could not be added by hand or compressed. They are now a step kind (`step.pumping = fluid`, pseudo recipe `pump:<fluid>`: 1 s, 60 units, pumping speed as crafting speed, like Factory Planner). Pumped fluids are inexhaustible. The vanilla 2.1 pump has no fixed fluid (it takes the fluid tile it stands on), so the line form has a "Fluid (pumps)" field; pumps with a fixed fluid ignore it. Pumps with no energy source (vanilla), electric (AAI) and burner pumps work.
- Import: pump lines are compiled from the prototype (no machine on the hidden surface; no modules or beacons apply). Compressing built pumps takes the fluid they hold.
- Boiler (`impostor-boil-*`) and electricity (generator) lines of Factory Planner now go to the plan's power list (boilers, steam engines and turbines, with the line's fuel and machine count), so they are simulated and returned like power equipment added by hand.
- Research: labs are a step kind (`step.lab = { ingredients, time }`, pseudo recipe `research:<packs>@<time>`: the packs of one unit, no product). Factory Planner's `impostor-research-*` lines import as labs (speed and consumption from the lab's modules; labs with beacons are refused), and a hand-made line takes a lab plus a technology whose unit cost it works at. The factory feeds finished units to the force's current research (`research_progress`, with the force's lab productivity and the modules') only while that research costs exactly the same packs and unit time; otherwise the labs wait, keep their packs and the status reads "no matching research" (engine `state.blocked`). The packs can come from inside the plan, so a science factory can research by itself. Lab speed research is applied only when the API exposes it (`force.laboratory_speed_bonus`).
- Still left out of an import (listed in the note): agricultural towers and rocket launches (`impostor-*`).
- Test: `labs` scenario.
- Test: `pumps` scenario.

### Loaders and partial operation (unreleased, after 0.10.1)
- **Loaders on the output port.** Vanilla loaders (and loader mods) did not unload the building's output port: the port
  prototype lacked the `player-creation` flag, which loaders need to see a container. Added to `port()` (item ports only).
  Found by bisecting against a vanilla linked chest; regression scenario `loaders` (a `loader-1x1` and a 2x1 `loader`).
- **Partial operation.** A building short of machines no longer idles until it has every one: it runs each line at the
  share of its machines it holds (`partial_shares` in `scripts/factory.lua`, `C.scale_partial` in the compiler), as long
  as it has at least one of every kind (machines, modules, beacons, power equipment). The share of a line is the lowest
  availability among the items it uses. So a plan sized for 33 furnaces runs with 2 of them, slower, and the status says
  "running with the machines it has (slowest line at N%)". With all machines it behaves as before (multiplier x N).
  If the reduced plan cannot be built (e.g. turbines without enough boilers) it waits as before. Scenario `partial`.
- **Shared machines (alternating).** Lines of identical machines (same machine, per-machine speed and power, fuel) form a
  group (`compiled.groups`). `E.rebalance` (engine.lua) lends the machines of a line held back by ingredients or output
  room to the others of its group: the lender keeps what it really used plus a margin (at least a tenth of its own),
  the rest split in proportion to machine count (`state.share[i]` multiplies a step's rate). A group never runs more
  machines than it owns; no recipe-switch cost is modelled. Lines with other modules, quality or fuel do not share.
  Unit test in `tests/engine_spec.lua`.
