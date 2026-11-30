# Conservative graph experiment

This is a small standalone Lua batch model, **not a playable mod or full simulation**. [Engine](../poc/engine/mods/hyper-engine-poc_0.0.1/engine.lua) has no Factorio dependency; the [scenario](../poc/engine/mods/hyper-engine-poc_0.0.1/scenarios/engine/control.lua) runs it in the actual game Lua environment. Executed 2026-11-30 with Factorio 2.1.25 build 88022, Space Age active and isolated write-data and mod folders; Factorio reported `Test passed at tick 0`.

## Model

A state has bounded integer inventories, capacities and an energy balance. Processes specify integer ingredient and product quantities and energy per full batch. A call visits processes once in fixed array order, completing at most one full batch each. It checks all required inputs, energy and final output capacities before any mutation, including the case where a material is both input and output. A successful batch removes each prescribed input, adds each prescribed output and debits energy. A rejected batch changes nothing. No-input processes are rejected. Cycles use actual buffers: an unseeded cycle cannot start, while a seeded cycle can proceed in the fixed process order. Integer counts are bounded to avoid ambiguous floating point integer precision.

The definition is trusted: the model reconciles outputs against supplied recipe stoichiometry; it cannot prove that arbitrary user-supplied recipes correspond to real Factorio prototypes or that declared inputs justify outputs. The compiler must verify recipes and all relevant modifiers before calling a production engine. Fixed ordering and whole batches are intentional simplifications and can differ from native machines and their fairness or transients.

## Executed assertions

- Successful two-output batches debit specified ingredients and energy; missing ingredients and insufficient energy cause no mutation.
- Full output capacity blocks the entire transaction, including byproducts, inputs and energy.
- A two-process cycle without a seed does no work; with a seed it cycles only while enough energy remains, retaining material when only one process can complete.
- A material appearing as both input and output is checked against its net final capacity.
- A zero-input resource-producing recipe is rejected.

No randomized property testing, multiplayer or save/load has been run. No time, speed, energy network, fuel, fluid, fluid temperature, catalysts beyond explicit inputs/outputs, machine inventories, probability, quality, spoilage, modules, productivity, beacon, pollution, item identity, statistics, recipe validation, dynamic changes, native entity interactions, graph compilation, SCC analysis, fairness or performance benchmarks are implemented. The experiment is not evidence that these work or that this model achieves native equivalence.

For reproduction, create a **new empty** write-data directory and matching Factorio config, then run `factorio --config <isolated-config> --mod-directory <poc/engine/mods> --test-scenario hyper-engine-poc/engine --test-ticks 100`. Use the isolated runner below. Check the log for both `HYPER_ENGINE tests passed` and `Test passed at tick 0`; a test-tick timeout can return success without exercising assertions. Preserved runtime output is excluded via the local `.gitignore`.

Safe repeatable runner: `./poc/engine/run.ps1 -FactorioExe "<path to factorio.exe>"` creates a unique isolated directory per invocation. Use `-Scenario <name>` to select a different scenario. Earlier local configs are retained only as historical evidence and must not be reused.
