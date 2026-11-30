# Factory Planner interface experiment

Executed 2026-11-30 on Factorio 2.1.25 build 88022, Space Age enabled, Factory Planner 2.1.22. The user's installed planner archive SHA-256 was `007c343fa1ed0d32d58863774d05f64773fb8b05bc1a5eeb365af93a96d0a4c2`. The archive was copied to an isolated mod directory; the user's installation, mod configuration and saves were not modified. The test used its own config and write-data directory.

The `hyper-planner-poc/probe` headless scenario called `remote.call("fp-interface", "export_current_factory", player.index)` on a new test player. Factorio reported `result_type=nil` and `Test passed at tick 1` with process exit 0. The interface and method existed; a valid-range but nonexistent player index 65536 returned nil. An earlier exploratory test using index 999999 failed with a Factorio bounds exception; callers must validate player indices and handle remote errors. The test did not create an actual plan or validate a non-nil export.

The installed ZIP was copied for this test; the independently cloned upstream source says the method returns `current_factory:pack(true)` and supplies an undocumented table, including solver results. Current upstream source and actual ZIP need a precise comparison before binding the adapter to that source revision. An actual solved factory with cycles, modules, beacons, quality, technology and Py needs to be exported and compared to its source. Until then no fidelity claim is justified.

## Reproducing

The test mod and scenario are under `poc/planner/mod`. Use a fresh, isolated Factorio `--config` with its own `write-data`, a fresh `--mod-directory` containing this mod and a copy of the exact Factory Planner archive. Run `factorio --config <isolated-config> --mod-directory <isolated-mods> --test-scenario hyper-planner-poc/probe --test-ticks 300`. Capture exit code and `HYPER_PLANNER_POC` log entry. Never point the test at a user's normal configuration or save. Runtime files and copied third-party archive remain ignored locally; their deletion or overwrite requires the owner's archive-and-verify rule.

Sources: [Factory Planner data interface](https://github.com/ClaudeMetz/FactoryPlanner/blob/master/data-interface.md), [implementation](https://github.com/ClaudeMetz/FactoryPlanner/blob/master/modfiles/backend/handlers/interface.lua), [Factorio API](https://lua-api.factorio.com/latest/classes/LuaBootstrap.html).

## Super Factory source availability

The [mod portal](https://mods.factorio.com/mod/super-factory) lists version 1.0.2, MIT and source URL N/A. Public searches did not locate an author repository or merge request; this is not proof none exists. The exact released ZIP is installed locally. Inspection of its `control.lua` lines 523–535 shows research-finished and research-reversed handling, while `scripts/plan.lua` line 69 rejects spoiling items and `scripts/direct-modules.lua` line 15 rejects spoiling modules. These are inspection findings, not runtime validation or a complete behavior audit. No upstream change was published.
