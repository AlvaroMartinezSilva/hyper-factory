# Hyper Factory

A Factorio 2.1 mod that compresses a built production area into one simulated factory, with Pyanodons as the primary target. **Status: early alpha (0.1.0), playable for solid-item chains on electric machines.**

## How to use

1. Research **Hyper Factory** (needs Automation 2 or Electronics) and craft a Hyper Factory frame.
2. Build and tune the real production area as usual: machines, recipes, modules, beacons. For Pyanodons farms and breeders, insert the creature module; machines without one are rejected because they are effectively stopped.
3. Take the **Hyper Factory compressor** from the shortcut bar. Alt-select an area to preview, or select it to compress. The frame must be in your inventory. Machines, modules and beacons go into the factory's escrow and are replaced by one Hyper Factory item that carries the plan.
4. Place the Hyper Factory. Feed the input ports on the west and north sides and empty the output ports on the east and south sides; ports on the same side share one inventory. Connect it to the electric network.
5. Open a port to see the status panel. **Unpack** returns every machine, module and beacon, the frame, and all buffered items.

Mined factories keep their plan, progress and buffers in the item, so they can be moved.

## What is simulated

- Speed, productivity and consumption come from the live machines, so modules, beacons and Py TURD hidden beacons are exact. See [ADR-006](docs/DECISIONS.md).
- Each recipe is its own step. Steps advance in dependency order with bounded internal buffers. When only part of a chain has inputs, that part still runs and its intermediates wait for later. Independent lines run in parallel, and contested inputs are shared proportionally. Only whole crafts happen. See [ADR-007](docs/DECISIONS.md) and [the engine](docs/SIMULATION_ENGINE.md).
- Probabilistic and productivity-excluded outputs are exact over time (expected value with deterministic carry). This matters because Py has 3,485 probabilistic recipes, and 2,012 recipes have outputs excluded from productivity; see the [Py census](docs/PY_MODULE_CENSUS.md).
- Energy uses the real power plus a configurable surcharge (default 10 %). A shortage slows every step like a brownout. Pollution and production statistics are reported.
- Updates are deterministic and spread across ticks; the interval is a map setting.

## Not supported yet

Fluids, burner or fuel machines, quality, spoilable items, mining drills, labs, the circuit network, Factory Planner import. Blueprints place unconfigured frames. These are rejected with a clear message, never simulated wrongly. See [progress](docs/PROGRESS.md) for the roadmap.

## Tests and measurements

- `tools/.venv/Scripts/python tests/run_lua_tests.py`: engine unit tests (conservation, determinism, partial chains, energy).
- `python tests/run_ingame.py vanilla`: a compressed chain against an identical native chain, with real inserters on the ports.
- `python tests/run_ingame.py py 400000`: needs the pinned Pyanodons set from `poc/py/versions.sha256`.
- `python tests/run_ingame.py bench <ticks> native:N|hyper:N:F`: UPS benchmark. The results and method are in [performance](docs/PERFORMANCE_STRATEGY.md).

Research, feasibility experiments and decisions are in [docs/](docs/). Research source checkouts are kept locally in `research/sources/` and are excluded from Git. No upstream code has been incorporated.

## License

MIT, see [LICENSE](LICENSE). Third-party mods referenced in research (Pyanodons, Factory Planner, Super Factory and others) keep their own licenses and are not included in this repository.
