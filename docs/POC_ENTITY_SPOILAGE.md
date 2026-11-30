# Entity, blueprint and spoilage API PoC

Run 2026-11-30 against locally installed Factorio 2.1.25 build 88022, Space Age enabled. Test mod and scenario: `poc/entity/mods/hyper-poc_0.0.1`. A separate configuration and mod directory were used; no existing save or user mod was changed. The run log reported `Test passed at tick 181`.

Observed: a fixed custom container prototype could be placed by script; a blueprint could capture it, retain a `design_version` tag through export/import, and a custom perishable item in a script-created inventory automatically spoiled into its configured result after 120 ticks. This verifies only those narrow paths. It does not validate item freshness propagation through crafting, native production equivalence, blueprint construction/ghost revival, lifecycle cleanup, metadata preservation across transfers, reloading or multiplayer.

Reproduce from project root with `./poc/entity/run.ps1 -FactorioExe "<absolute path to factorio.exe>"`. Each run uses a new isolated directory and verifies the test completion marker and process exit code. This PoC uses a distinct write directory, so do not point it at existing saves or user configuration.

The later user decision freezes spoilage inside a compressed machine; this test establishes only the native default and does not demonstrate that freeze behavior.
