# Hyper Factory

A Factorio 2.1 mod that compresses a built production area into one simulated factory, with Pyanodons as the primary target. **Status: alpha (0.6.1). Playable for item and fluid chains on electric, burner, fluid-fuel and heat machines, with quality, Factory Planner import and an output multiplier; not yet tried by hand in a long playthrough.**

## How to use

1. Craft a Hyper Factory frame (no research). You can skip step 2 and 3 and configure the frame by hand, see **Configuring by hand** below.
2. Build and tune the real production area as usual: machines, recipes, modules, beacons. For Pyanodons farms and breeders, insert the creature module; machines without one are rejected because they are effectively stopped.
3. Take the **Hyper Factory compressor** from the shortcut bar. Alt-select an area to preview, or select it to compress. The frame must be in your inventory. Machines, modules and beacons go into the factory's escrow and are replaced by one Hyper Factory item that carries the plan.
4. Place the Hyper Factory and connect it to the electric network.
   - **Items:** feed the input ports on the west and north sides and empty the output ports on the east and south sides. All item input ports share one inventory, and so do all item output ports.
   - **Fluids:** each fluid gets its own pipe port, marked with the fluid's icon: inputs on the west and north, outputs on the east and south. Connect one pipe per fluid.
   - **Heat:** a factory with heat machines gets a heat port on the west side, one tile above the middle. Connect heat pipes to it.
   - **Circuits:** item ports take red and green wires and send their contents, like a chest. All input ports share one inventory, so each sends the same signal; the same for outputs. Fluid ports are pipes, which cannot take wires: put a tank or a pump on the pipe to read a fluid. Wires to ports are not kept in blueprints.
5. Open a port to see the status panel. **Unpack** returns every machine, module and beacon, the frame, and all buffered items. Buffered fluids are lost, like fluid left in a mined machine.

A mined factory keeps its plan, progress and buffers in the item, so it can be moved.

**Configuring by hand.** Place an empty frame and click it (or one of its ports) to open the panel; its **Lines** tab adds machines without Factory Planner or built machines: pick a machine, a recipe (crafting machines and furnaces) or a resource (mining drills), a count and optionally a fuel, and press Add. Machines in your inventory move into the factory; otherwise it asks for them at its input port. A burner machine with no fuel chosen burns coal (else the first allowed fuel) taken from the input port, so **a burner mining drill runs on coal fed to the input port**, an electric one on the grid. A mining drill's deposit is treated as inexhaustible, like Super Factory's virtual deposit; oil and other infinite resources, and drills that need a fluid they cannot take, are refused. Lines added by hand can be removed again with their x button.

**Mining drills** can also be compressed from the real thing: select them on their ore, and the factory keeps the resource, speed, modules and fuel.

**Pause and management center.** Shift + P on a hovered factory pauses or resumes it (a paused factory keeps its buffers and machines). Ctrl + Shift + F, or the **Management center** button in a panel, lists every factory of your force with its state, location and lines, and pauses or resumes one or all. The panel has tabs: Overview, Lines, Power, Stock.

**Output multiplier.** The âˆ’ and + buttons in the panel (Shift for steps of 10) set how many copies of its machines a factory runs, from 1 to 1000. Everything scales: speed, power, fuel, heat and pollution. A factory runs at the largest multiplier its machines pay for: raise it, and it keeps running at the old multiplier until the extra machines, modules and beacons reach its input port. Lower it, and the surplus comes out of the output port. Mined factories and blueprints keep the multiplier; a blueprint asks for all the copies.

**Blueprints** keep the plan but not the machines. A factory built from a blueprint shows "needs machines" until the machines, modules and beacons are delivered to its input port. It takes them into escrow, then starts.

**Factory Planner import.** With [Factory Planner](https://mods.factorio.com/mod/factoryplanner) installed, open a factory in it and press the **Import from Factory Planner** shortcut (or type `/hf-import-fp`). Each line is built for a moment on a hidden surface, with its machine, modules, beacons and fuel, so its speed, productivity and energy are read from a live machine, the same as when compressing (Py hidden beacons included). The line is then scaled to Factory Planner's machine count, rounded up. You get a packed factory that works like a blueprint: once placed, it waits until the machines, modules and beacons it lists reach its input port. It costs a frame, like compressing. Lines that are switched off in Factory Planner, or that it gives 0 machines, are skipped, and you are told which.

## What is simulated

- Speed, productivity and consumption come from the live machines, so modules, beacons and Py TURD hidden beacons are exact. See [ADR-006](docs/DECISIONS.md).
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
- more than 6 input or 6 output fluids per factory;
- Factory Planner research, mining and pumping lines (`impostor-*`), which are left out of an import with a note;
- negative quality effects on machines that allow them (they count as 0, the default limit).

These are not part of a factory; selected ones are left standing:
- labs, which work on the force's current research;
- rocket silos, including the Py mega-farm, which grows ore patches for harvesters instead of making items.

See [progress](docs/PROGRESS.md) for the roadmap.

**Pyanodons coverage (measured):** the `pycompile` test builds one machine for each of the 6,937 visible Py recipes, adding the creature module or fuel a player would, and compresses it. Furnaces are filled with their ingredients and run until they pick the recipe themselves.
- **Compiles:** 6,840 (98.6 %).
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
