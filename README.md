# Hyper Factory

A Factorio 2.1 mod that runs a whole production chain in one simulated building, with Pyanodons as the primary target. **Status: alpha (0.10.1). Playable for item and fluid chains on electric, burner, fluid-fuel and heat machines and mining drills, with power equipment, quality, research and Pyanodons TURD applied to placed factories, robot delivery of machines, power export, a plan library, Factory Planner import, three building sizes and an output multiplier; not yet tried by hand in a long playthrough.**

## How to use

Like Super Factory, buildings are empty and plans live in a **plan library** (one per force). You make a plan, then bind it to a building.

1. **Make a plan**, in one of three ways. Each lands in the library (Ctrl + Shift + F, **Plan library** tab):
   - **Plan maker** (shortcut bar): build and tune the real production area as usual (machines, recipes, modules, beacons; for Pyanodons farms and breeders, insert the creature module, or the machine is rejected because it is effectively stopped). Select the area to save its plan and pick the machines up into your inventory, with their modules and contents. Alt-select to save the plan and leave the machines standing.
   - **Import from Factory Planner**, see below.
   - **By hand**: **New empty plan** in the library, then add lines and power equipment with its forms.
2. **Craft a building** (no research): small (5x5, a wooden chest), medium (7x7, an iron chest) or large (9x9, a steel chest). They differ only in how many fluid ports fit on their edges: 6, 8 and 12 inputs and as many outputs. The library shows the smallest building each plan fits. The medium and large costs are our choice and not balanced yet.
3. **Place it, click it, and bind a plan.** The window lists the library's plans that fit and a **Bind** button. The machines, modules and beacons the plan lists are taken from your inventory and the input port, and construction robots bring what is missing; until all are there the building waits ("needs ..."). **Insert equipment from inventory** moves what is still missing. **Change plan** binds another plan; **Unbind** empties the building and gives its machines, modules and buffered items back.
4. Connect the building to the electric network.
   - **Items:** a building has exactly two item inventories. The **input** covers the whole building except its east column and is a requester chest: each item the plan needs (missing machines, ingredients, fuel) owns fixed, filtered slots, and one logistic request section asks the network for all of them, so logistic robots keep it filled (2 stacks per ingredient requested; up to 20 stacks of room for belts and inserters; missing machines are requested until they arrive). The slots after those, but a few spare ones for equipment, are closed. The **output** is the east column. Inserters and belts work on both, and the slot filters and bar are visible in their inventory windows.
   - **Fluids:** each fluid gets its own pipe port, marked with the fluid's icon: inputs on the west and north, outputs on the east and south. Connect one pipe per fluid.
   - **Heat:** a factory with heat machines gets a heat port on the west side, one tile above the middle. Connect heat pipes to it.
   - **Circuits:** item ports take red and green wires and send their contents, like a chest. All input ports share one inventory, so each sends the same signal; the same for outputs. Fluid ports are pipes, which cannot take wires: put a tank or a pump on the pipe to read a fluid. Wires to ports are not kept in blueprints.
5. Clicking the building opens its window, like the original's panel: title bar, status card (pause, multiplier, copies running), live power (only when the plan has power equipment), and tabs: Overview, Products, Ingredients, Equipment, Lines and Power (hidden without power). Rates can be shown per tick, per second or per minute. **Input inventory** and **Product inventory** open the two inventories, with a bar that leads back; **Insert from inventory** moves what the building lacks (missing machines, then ingredients and fuel, two stacks each) from your inventory into the input.

**Product limits and the final product.** In the Products tab, type the most you want to keep of a byproduct (the output inventory counts): when it is reached, the machines making it stop and use no ingredients, fuel or energy, and those that only feed them stop as their buffers fill. An item the factory also uses inside (coal that is fuel and product) can be limited too: only the surplus that leaves is limited. The star marks the **final product**, which is never limited.

Mining a building gives back an empty building item plus its machines, modules and buffered items; the plan stays in the library. Buffered fluids are lost, like fluid left in a mined machine. Packed factory items from saves before 0.8 still place and work as before, and the plans of factories placed in older saves are added to the library when the save is loaded.

**Plan library.** Search, rename, copy and delete plans; see what a plan makes and needs per minute, its lines with machines and modules, its power equipment and the equipment to deliver. Editing a plan (adding or removing a line or power equipment) makes a new version; buildings keep the version they run until you press **Update to vN** in their window, and deleting a plan never stops a building. The last 10 versions are kept.

**Modules.** Each line keeps the exact modules and beacons of its machines (Py creature modules are mandatory), so a plan's speed and productivity match the real machines. There are no extra module slots on the building itself.

**Lines by hand.** In the library form, pick a machine, a recipe (crafting machines and furnaces) or a resource (mining drills), a count and optionally a fuel, and press Add. A burner machine with no fuel chosen burns coal (else the first allowed fuel) taken from the input port, so **a burner mining drill runs on coal fed to the input port**, an electric one on the grid. A mining drill's deposit is treated as inexhaustible, like Super Factory's virtual deposit; oil and other infinite resources, and drills that need a fluid they cannot take, are refused. Lines added by hand can be removed again with their x button.

**Mining drills** can also be compressed from the real thing: select them on their ore, and the factory keeps the resource, speed, modules and fuel.

**Pause and overview.** Shift + P on a hovered building pauses or resumes it (a paused building keeps its buffers and machines). Ctrl + Shift + F, or the **Overview** button in a building's window, opens the overview. Its **Factories** tab lists every building of your force with its state, size, plan, observed output per minute of the main product against the planned rate, and location; search by plan name, filter by state (working, needs attention, paused, empty), locate a building on the map, open it, and pause or resume one or all shown. Its **Plan library** tab is described above.

**Output multiplier.** The âˆ’ and + buttons in the panel (Shift for steps of 10) set how many copies of its machines a factory runs, from 1 to 1000. Everything scales: speed, power, fuel, heat and pollution. A factory runs at the largest multiplier its machines pay for: raise it, and it keeps running at the old multiplier until the extra machines, modules and beacons reach its input port. Lower it, and the surplus comes out of the output port. Changing to another plan, or updating to a newer version, keeps the multiplier. Blueprints keep it too and ask for all the copies.

**Blueprints** keep the bound plan but not the machines. A building built from a blueprint is bound to that plan (added to the library if it is not there) and shows "needs machines" until the machines, modules and beacons are delivered to its input port. It takes them into escrow, then starts.

**Factory Planner import.** With [Factory Planner](https://mods.factorio.com/mod/factoryplanner) installed, open a factory in it and press **Import from Factory Planner**: a button in the building's window (shown while choosing a plan; when the import ends the window comes back with the new plan ready to bind), a button in the plan library, a shortcut in the shortcut bar, or `/hf-import-fp`. Each line is built for a moment on a hidden surface, with its machine, modules, beacons and fuel, so its speed, productivity and energy are read from a live machine, the same as with the plan maker (Py hidden beacons included). The line is then scaled to Factory Planner's machine count, rounded up. The result is a new plan in the library, named after the Factory Planner factory. Lines that are switched off in Factory Planner, or that it gives 0 machines, are skipped, and you are told which.

## What is simulated

- Speed, productivity and consumption come from the live machines, so modules, beacons and Py TURD hidden beacons are exact. See [ADR-006](docs/DECISIONS.md).
- **Research and Pyanodons TURD keep applying after a plan is made.** Each line keeps its machine's own effects apart from research, so recipe productivity and mining productivity researched later (or reversed) reach factories at once, like native machines. A TURD upgrade chosen later in Pyanodons' window changes the machines' module effects, and swaps recipes and machines, within 5 seconds (Pyanodons raises no event for it, so its published Factory Planner interface is polled). Plans made before 0.9 keep their numbers. See [ADR-010](docs/DECISIONS.md).
- **Power export.** In the building's Power tab, **Export surplus power to the grid** makes the factory a power source for the network its building is connected to: free sources (solar, Py wind) give the network what they make beyond the factory's needs, accumulators discharge into it, and generators burn fuel for what the network takes, no more. Off by default. Tested against real radars: a compressed boiler and steam engine fed two radars, 600 kW exactly, and the coal burned equals the electricity exported plus the steam held in the factory's bounded internal buffer; a compressed Py wind turbine fed them too.
- **Robots fill the input.** The input is a requester chest with one request section: while a building lacks machines, modules or beacons, and to keep its ingredients and fuel stocked, logistic robots bring them from the network.
- **Power equipment without registering.** Renewables (solar panels, wind turbines, accumulators) put in the input join the plan by themselves, scaled by the multiplier; boilers, engines and other generators that need fuel or fluids are registered through the form. Generators burn only what is needed, so a factory with little or no consumption uses almost no fuel; a short supply slows the machines evenly and a surplus can be exported.
- **Energy storage.** A plan made only of accumulators (no machines) stores grid energy while the network has surplus and gives it back when the network asks, within the accumulators' flow limit.
- Each recipe is its own step. Steps advance in dependency order with bounded internal buffers. When only part of a chain has inputs, that part still runs and its intermediates wait for later. Independent lines run in parallel, and contested inputs are shared proportionally. Only whole crafts happen. See [ADR-007](docs/DECISIONS.md) and [the engine](docs/SIMULATION_ENGINE.md).
- Probabilistic and productivity-excluded outputs are exact over time (expected value with deterministic carry). This matters because Py has 3,485 probabilistic recipes, and 2,012 recipes have outputs excluded from productivity; see the [Py census](docs/PY_MODULE_CENSUS.md).
- Energy uses the real power plus a configurable surcharge (default 10 %). A shortage slows every step like a brownout. Pollution and production statistics are reported.
- **Fluids** are read from and written to the whole connected pipe network, with temperature checks against each recipe's range. A fluid made at a temperature its consumers reject, such as Py steam coolers, leaves through its own output port instead.
- **Burner machines** burn the fuel they had when compressed, in exact fractions per craft. Burnt results, such as Py ash, come out as products.
- **Fluid-fuel machines** (Py glassworks and others) burn their fuel fluid through their own input port, in exact amounts per craft: the machine's energy divided by the effectivity and the fluid's fuel value, or its heat above the default temperature for heat-carrying fluids. One craft can need more fluid than a pipe holds, so each fluid input pulls into a bounded internal stash (two crafts plus two updates of demand). Fluid in the stash is lost on unpack, like fluid in a mined machine.
- **Void-energy machines** (free energy) need no power.
- **Heat machines** (Py turns the electric furnace into one) take their energy from a heat port that heat pipes connect to, in joules per craft, while the port stays above the machines' minimum working temperature.
- **Quality.** Recipes of any quality take ingredients of that quality. Quality modules and beacons split the products by quality with the expected spread: one level up with chance effect × `next_probability`, then each further level with `chain_probability`, never past a quality the force has unlocked. Checked against 20 native machines over 71,980 gears: 9.95 % upgraded against 10 % expected, and 10.2 % of those went one more level against 10 %.
- **Outputs that share one roll** (Py uranium separation gives one isotope or the other) are exact over time per output.
- **Idle furnaces** are compressed with the recipe they last smelted.
- **Spoilable items** do not age inside the factory, as the owner chose. In the ports they spoil normally, and moving them never makes them fresher.
- Updates are deterministic and spread across ticks; the interval is a map setting.

## Not supported yet

These are rejected with a clear message and never simulated wrongly:
- more than 12 input or 12 output fluids per plan (the large building; small and medium take 6 and 8);
- Factory Planner pseudo lines other than mining and offshore pumping (agricultural towers and rocket launches: `impostor-*`; boilers and generators become power equipment, research lines become labs that research the force's current technology when it costs the same packs and time), which are left out of an import with a note. Offshore pumps (`impostor-<fluid>-pumped` and `-tile`) are supported, in imports, hand-made lines and compressed pumps; the pumped fluid is treated as inexhaustible, like water tiles;
- negative quality effects on machines that allow them (they count as 0, the default limit).

These are not part of a factory; selected ones are left standing:
- labs, which work on the force's current research;
- rocket silos, including the Py mega-farm, which grows ore patches for harvesters instead of making items.

See [progress](docs/PROGRESS.md) for the roadmap.

**Pyanodons coverage (measured):** the `pycompile` test builds one machine for each of the 6,939 visible Py recipes, adding the creature module or fuel a player would, and compresses it. Furnaces are filled with their ingredients and run until they pick the recipe themselves.
- **Compiles:** 6,842 (98.6 %).
- **Not supported:** 96 recipes of the Py mega-farm (a rocket silo, see above).
- **Test limit:** 1 furnace that picks a different recipe from the same ingredients.

## Tests and measurements

`python tests/run_all.py` runs everything below in parallel (`--skip-py` for the base game only, `--only a,b` for some).

- `tools/.venv/Scripts/python tests/run_lua_tests.py`: engine unit tests (conservation, determinism, partial chains, energy).
- `python tests/run_ingame.py vanilla`: a compressed chain against an identical native chain, with real inserters on the ports.
- `python tests/run_ingame.py fluids|burner|blueprint 4400`: fluid chain with back-pressure, burner furnaces with fractional fuel, blueprint factory that waits for its machines.
- `python tests/run_ingame.py saspoil 2000`: Space Age biochamber with spoilable fuel and ingredients; checks that freshness is kept.
- `python tests/run_ingame.py saquality 37000`: quality modules and an uncommon recipe; compares the quality spread with 20 native machines.
- `python tests/run_ingame.py pyfluidfuel`: Py glassworks burning natural gas; checks the fuel per craft.
- `python tests/run_ingame.py pyheat 20000`: Py heat-powered electric furnace on a heat port; checks the heat per craft.
- `python tests/run_ingame.py multiplier 3000`: one gear machine at x1 (15 gears in 600 ticks), x3 requested without machines (keeps x1, asks for 2), machines delivered (45 gears, 3x power), x2 (surplus machine comes out), blueprint asks for x2; wired ports send their contents (398 plates in, 7 copper out, exact).
- `python tests/run_ingame.py fpvanilla` and `python tests/run_ingame.py pyfp 1000`: Factory Planner import (needs the pinned `factoryplanner_2.1.22.zip`). Vanilla: gears with modules and beacons plus coal furnaces, compared with native machines, then placed and run. Py: a breeder with its creature module and Py hidden beacons, compared with a native machine.
- `python tests/run_saveload.py`: a headless server saves mid-production and a new process loads it; ledgers, buffers and the fluid stash must survive.
- `python tests/run_ingame.py py 400000` and `python tests/run_ingame.py pycompile 600`: need the pinned Pyanodons set from `poc/py/versions.sha256`.
- `python tests/run_ingame.py bench <ticks> native:N|hyper:N:F`: UPS benchmark. The results and method are in [performance](docs/PERFORMANCE_STRATEGY.md).

Research, feasibility experiments and decisions are in [docs/](docs/). Research source checkouts are kept locally in `research/sources/` and are excluded from Git. No upstream code has been incorporated; the only upstream material is the factory art listed below.

## License

MIT, see [LICENSE](LICENSE). Third-party mods referenced in research (Pyanodons, Factory Planner and others) keep their own licenses and are not included in this repository.

The factory sprite, its shadow and its icon (`mod/hyper-factory/graphics/`) are the small building of [Super Factory](https://mods.factorio.com/mod/super-factory) 1.0.2, which is MIT licensed (copyright 2022 Patrick 'Quezler' Mounier; Super Factory is by Chand, based on Magic Huts). The license text is in `mod/hyper-factory/LICENSE-super-factory.txt`. The frame recipe also follows that building's small tier: one wooden chest, 10 s, no research.
