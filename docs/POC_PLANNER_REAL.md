# Factory Planner solved factory export proof of concept

Executed 2026-11-30 using Factorio 2.1.25 build 88022, Space Age and locally installed Factory Planner 2.1.22 (archive SHA-256 `007c343fa1ed0d32d58863774d05f64773fb8b05bc1a5eeb365af93a96d0a4c2`). Each run creates a separate mod and write-data directory under ignored `poc/planner-real/runs/`; no user installation, mod archive or save is modified. Preserve these runs under the owner's archive-and-verify rule.

## Method and scope

Factory Planner's public `fp-interface.export_current_factory` does not expose a public method to construct a plan. The PoC unpacks a copy of the exact installed archive and adds a test-only remote helper, which calls Factory Planner's own internal factory, recipe, machine, module and solver methods. A separate scenario invokes that helper, then requests the result through the original public export method. This is a genuine Factory Planner solver result, but setup depends on private implementation details and is not an end-to-end UI test; the injected helper must never be treated as part of the production adapter.

## Measured results

- Simple fixture: a single `iron-gear-wheel` line requested at internal amount 60. The exported `Factory` contains one `Floor` and one `Line`, `assembling-machine-1`, machine amount 60, product amount 60, iron-plate amount 120, and `custom-electric-power` amount 4,650,000. Scenario assertions passed at tick 11.
- Module and beacon fixture: same target, `assembling-machine-3` with two normal-quality `speed-module`s, one normal-quality `beacon` with two speed modules, `amount=1` and `amount_per_machine=0.25`. The exported module and beacon prototypes, qualities, counts and values matched; the solver produced machine amount 12 and power amount 17,340,000. Assertions passed at tick 11.

Numbers are the values returned by the interface; display-unit conversions and the semantics of beacon coverage and `amount_per_machine` need separate validation against the user interface and actual factory layout. The test scripts check structure, IDs and key amounts, not graphical behavior or native gameplay equivalence. Detailed JSON is recorded in ignored run logs.

The observed export includes `items`, `top_floor.lines`, recipe and machine prototype references, normal quality, nested `module_set.modules`, beacon metadata, products and ingredients. Its schema is explicitly undocumented upstream; build a version-pinned parser with strict validation and fixtures. This does not establish support for nested floors, multiple recipes, Py beacons or machines, TURD, fluids, spoilage, research changes, or multiplayer.

## Reproduction

Run `python poc/planner-real/run.py assertions` for the basic fixture or `python poc/planner-real/run_modules.py modules` for the module/beacon fixture. The scripts use the Windows Steam executable and installed Factory Planner ZIP paths documented above. Each run creates a new unique directory; inspect its `write-data/factorio-current.log` for `HYPER_FP_REAL_ASSERTIONS`, `HYPER_FP_MODULES` and `Test passed`. No existing directories are removed or overwritten.

Source references: [Factory Planner documented data interface](https://github.com/ClaudeMetz/FactoryPlanner/blob/master/data-interface.md), [implementation](https://github.com/ClaudeMetz/FactoryPlanner/blob/master/modfiles/backend/handlers/interface.lua), and [Factorio API](https://lua-api.factorio.com/latest/classes/LuaBootstrap.html).
