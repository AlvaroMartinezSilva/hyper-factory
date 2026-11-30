# Electric interface runtime flow-limit conditions

Observed on Factorio 2.1.25 build 88022, Space Age active, 2026-11-30. These are exploratory scenarios with logged observations; `script.finish_test(true)` confirms completion, **not** assertions about the network. The prototypes each have a 60 kJ buffer and 60 kW input/output limits. Producer and consumer internal power rates were zero. Energy was manually placed into the producer buffer for testing; no fuel or generation was modeled.

## Observed conditions

In [flow-conditions](../poc/energy/mods/hyper-energy-poc_0.0.1/scenarios/flow-conditions/control.lua), a source and sink were created without a pole; script wrote the source output limit to 500 and sink input limit to 250, and getters returned those values. At tick 2 a pole was created. At tick 3 the source had decreased from 60,000 to 59,000 J and the receiver had increased from 0 to 1,000 J. The transfer continued at 1,000 J per tick during the following changes:

| Change | Observation |
|---|---|
| Switch both interfaces to primary output/input at tick 6 | Source 56,000 J at tick 6, 55,000 J at tick 7. |
| Switch to secondary output/input at tick 10 | Source 52,000 J at tick 10, 51,000 J at tick 11. |
| Destroy test pole after tick 14 and recreate it at tick 15 | Source 48,000 J at ticks 14 and 15, 47,000 J at tick 16. |
| Create a second pair and pole later, applying limits before their pole | Source 59,000 J / sink 1,000 J at tick 22; 56,000 J / 4,000 J at tick 25. |

A separate [flow-zero](../poc/energy/mods/hyper-energy-poc_0.0.1/scenarios/flow-zero/control.lua) scenario set both runtime limits to zero, switched to primary modes and connected a pole. Getters returned zero, yet the source decreased from 60,000 to 59,000 J at tick 1 and to 50,000 J at tick 10; the receiver gained the same amounts.

These observations reproduce the discrepancy reported in [POC_ENERGY_UNITS.md](POC_ENERGY_UNITS.md), including mode change, reconnection and later construction. They do **not** establish why values were not reflected in the observed transfer, whether a special setup is needed, or how every prototype and mode behaves. They do not prove a Factorio defect. Until a further controlled explanation is verified, do not base conservation or a throughput cap on these setters alone. Test additional prototype settings, modes, and interaction with native producers and consumers before using dynamic limits.

## Reproduction

Run `./poc/energy/run.ps1 -FactorioExe "<path to factorio.exe>" -Scenario flow-conditions` and again with `-Scenario flow-zero`. Each invocation creates a distinct isolated run directory. Check `HYPER_FLOW` or `HYPER_FLOW_ZERO` lines directly: a successful test exit only confirms the script reached its final tick. The observed runs are stored locally under ignored `poc/energy/runs/46cfc1e2-13de-44c3-b159-9af5e798c55d/` and `poc/energy/runs/97544b73-1a8c-4b2b-a6c0-7f011d0bfa3b/`; preserve them under the owner's data rule.
