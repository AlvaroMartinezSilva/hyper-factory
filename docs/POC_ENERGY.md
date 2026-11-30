# Electric interface experiment

Executed 2026-11-30 using Factorio 2.1.25 build 88022, Windows, Space Age and built-in expansion components, with a separate write-data directory and isolated mod directory. No user save or mod directory was used. This is a feasibility experiment, not a production energy implementation or proof of general equivalence.

## Setup

[`poc/energy/mods/hyper-energy-poc_0.0.1`](../poc/energy/mods/hyper-energy-poc_0.0.1) defines two electric-energy interfaces with 60 kJ buffers, 60 kW flow limits and secondary output/input priorities. A pole connects them. The source buffer is initially manually filled with 60 kJ, has zero production; the receiver requests 60 kW. The [scenario](../poc/energy/mods/hyper-energy-poc_0.0.1/scenarios/accounting/control.lua) asserts observations and calls `script.finish_test(true)` after testing depletion, a partial transfer and disconnection.

## Observed results

| Scenario observation | Source energy | Receiver energy |
|---|---:|---:|
| Initial, tick 0 | 60,000 J | 0 J |
| Connected, tick 1 | 59,000 J | 1,000 J |
| Depleted, tick 60 | 0 J | 1,000 J |
| Receiver consumed remaining energy, tick 61 | 0 J | 0 J |
| Inject 500 J after tick 61; partial delivery, tick 62 | 0 J | 500 J |
| Partial delivery consumed, tick 63 | 0 J | 0 J |
| Refill source and remove pole; tick 64 | 60,000 J | 0 J |

Factorio reported `Test passed at tick 65`. The 60 kW flow corresponds to 1 kJ per 60 Hz simulation tick. The receiver buffer observed at tick 1 is energy delivered into its buffer, not proof it had already powered work that tick. A scheduler must account for buffer state and tick ordering; it must not treat a configured 60 kW request as guaranteed consumption during brownouts. Source refill here is deliberate test injection and is not generation.

## Reproduction

Use the executable with `--config <isolated-config> --mod-directory <this-directory>/mods --test-scenario hyper-energy-poc/accounting --test-ticks 100`. Set `[path] read-data` in a new config to the installed Factorio data directory and `write-data` to a **new empty** isolated directory. Use the isolated runner below. Use a fresh write-data directory for each run to avoid overwriting logs or other existing data. The test checks its expected observations and Factorio's exit status; do not rely on `--test-ticks` alone since that can exit successfully without reaching `finish_test`.

Not tested: production into the grid, simultaneous generation/consumption, network priority competition, accumulators, power accounting under variable rates, per-tick ordering across other entity types, multiplayer, or energy neutrality of a compressed process. These remain blocking PoCs. Runtime-generated logs are local and excluded via the experiment's `.gitignore`; preserve them under the owner's data rule.

## Follow-up: runtime unit warning

A second observational scenario sets `source.power_production = 60000` with an initially empty 60 kJ buffer. At tick 1 the source held 59,000 J and the receiver 1,000 J; after switching production off at tick 60, the source decreased by 1,000 J per tick. The assignment therefore did **not** act like a 60 kW source in this test: it filled the buffer in one tick. Similarly, `sink.power_usage = 60000` was only observed behind a prototype flow limit of 60 kW; its numeric value should not be described as a proven 60 kW runtime setting. A follow-up should test runtime values of 1,000 against known joules per tick with explicit conservation assertions. The previous table is valid, but the statement that the receiver requests 60 kW is not established by that assignment. Treat runtime API numbers as unit-sensitive and never infer their units from prototype strings. This observational scenario was not an equivalence or generation-cost test.

Safe repeatable runner: `./poc/energy/run.ps1 -FactorioExe "<path to factorio.exe>"` creates a unique isolated directory per invocation. Use `-Scenario <name>` to select a different scenario. Earlier local configs are retained only as historical evidence and must not be reused.
