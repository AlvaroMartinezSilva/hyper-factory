# Electric interface runtime units and flow limits

Executed 2026-11-30 on Factorio 2.1.25 build 88022 with Space Age and an isolated write-data directory. These tests use the prototype and isolated mod in [poc/energy](../poc/energy/). Runtime observations are specific to this build, prototype, priority and arrangement; they are not a complete network model.

## Production and consumption

An isolated source's buffer started at 0 J and `power_production` was assigned 1000. An isolated consumer's buffer started at 6000 J and `power_usage` was assigned 1000. At tick 1 the source held 1000 J and the consumer 5000 J; at tick 2 they held 2000 J and 4000 J. Both were set to zero after tick 2 and remained at those values at tick 3. Assertions passed. These observations establish that these runtime values behave as 1000 J per tick in this setup, corresponding to 60 kW at 60 ticks per second. They are **not** 1000 W. This corrects the unverified runtime-unit description in the earlier [energy PoC](POC_ENERGY.md).

## Runtime network flow limit discrepancy

Two connected interfaces used prototypes with 60 kW input/output limits, equivalent to 1000 J per tick. The source buffer started at 60000 J and the receiver at 0 J; generation and usage were disabled. Script wrote `output_flow_limit=500` and `input_flow_limit=500`, and reading them back returned 500. The first test expected transfer of 500 J and **failed**: at tick 1 the source held 59000 J and receiver 1000 J. A second observational test changed the receiver setting to 250 after tick 2; readback showed 250, but the network continued transferring 1000 J per tick through tick 30, leaving each buffer at 30000 J. This is a reproduced observation, not a finding about the underlying cause or a claim that the setters never work. Prototype flow limits, mode, network registration, lifecycle or other details may matter and must be investigated before relying on dynamic limits. Setting and reading back a value alone did not establish its enforcement here.

The initial failed assertion is preserved at `poc/energy/runtime-units/factorio-current.log`; the observational run is in `runtime-units-delayed/factorio-current.log`, ignored locally. The passing [scenario](../poc/energy/mods/hyper-energy-poc_0.0.1/scenarios/units-delayed/control.lua) asserts producer/consumer values, while flow limits are logged observations rather than asserted behavior. Runtime output must be preserved under the owner data rule.

## Reproduction

Use a new empty isolated write-data directory and appropriate Factorio config; run `factorio --config <config> --mod-directory <poc/energy/mods> --test-scenario hyper-energy-poc/units-delayed --test-ticks 100`. Check `HYPER_UNITS` lines and `Test passed at tick 31`, since timeout success alone does not establish assertions ran. Use the isolated runner below. Brownouts, external native machinery, batteries, real generated power accounting and multiplayer remain untested.

Safe repeatable runner: `./poc/energy/run.ps1 -FactorioExe "<path to factorio.exe>"` creates a unique isolated directory per invocation. Use `-Scenario <name>` to select a different scenario. Earlier local configs are retained only as historical evidence and must not be reused.
