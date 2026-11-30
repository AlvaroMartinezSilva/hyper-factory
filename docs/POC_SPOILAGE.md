# Spoilage and freezing experiments

Executed 2026-11-30 using Factorio 2.1.25 build 88022 with Space Age. Each run used a fresh isolated config, mod directory and write-data directory. These tests are focused API experiments, not Hyper Factory feature validation, multiplayer or performance tests. Source scenarios are in `poc/spoilage/mod/scenarios/`; outputs and isolated runtime state are ignored locally and must be preserved under the owner's data rule.

## Native recipe and stack merging

The `probe` scenario cloned the vanilla assembling-machine-3 prototype solely to permit the native Space Age `bioflux` recipe's organic crafting category. It set both native ingredients, yumako mash and jelly, to 10% spoiled in one assembler and 70% in another, then provided energy. At tick 500 it observed four bioflux at 10.1157% and four at 70.1157%, respectively. Thus for this particular native recipe the result retains the different input freshness histories; this does not establish a general formula or test recipes with `reset_freshness_on_craft`.

When `LuaInventory.insert` inserted 10 yumako mash at 10% spoilage and 10 of the same kind at 70% into an empty inventory, Factorio merged them into one stack of 20 at 40%. A scalar item count alone cannot preserve distinct stack freshness histories. This specific insertion result does not prove all partial transfers, qualities or inventory arrangements behave identically. `insert` copies, it does not remove from the source: a production transfer must account for the actual inserted quantity and remove or reconcile it without duplication.

## Freeze and resume policy

The user requested frozen spoilage while items are inside the factory, with age preserved upon entry and aging resumed on exit. The `freeze` scenario sets each held item's writable `spoil_tick` forward by one for each elapsed tick. One yumako stack started at 70.000000% spoiled, still measured 70.000000% after 400 ticks, and remained at 70.000000% immediately after transfer to another inventory. After 100 ticks outside it measured 70.925926%. An unmodified comparison stack aged to 73.703704% by tick 400. Factorio reported test passed and exit code 0.

An earlier version accidentally adjusted tick 0 and shifted spoilage to 69.990741%, regenerating one tick of freshness. The final probe skips tick 0; production code must use elapsed-time accounting and prove no rejuvenation for insertion, merging, persistence, split stacks and tick boundaries. Resetting elapsed age or reconstructing a fresh item would be incorrect. This is a deliberately different gameplay rule from ordinary Factorio, not native equivalence.

Per-tick adjustment in the test costs one Lua write per frozen stack per tick; no UPS benchmark was performed. It has not been tested for real entity insertion and extraction ordering, items near expiration, native processing while held, mixed-age merging, quality, triggers, save/load, multiplayer or large inventories. A late/batched adjustment may let Factorio spoil an item before the script runs; do not assume periodic batches are safe. Investigate event ordering and alternative representations before implementation, and fail closed when safe preservation cannot be demonstrated.

Factorio documents writable [`spoil_tick` and `spoil_percent`](https://lua-api.factorio.com/latest/classes/LuaItemStack.html). For reproduction, copy the test mod into a fresh mod directory and run `factorio --config <isolated-config> --mod-directory <isolated-mods> --test-scenario hyper-spoilage-poc/probe --test-ticks 600`, then repeat with `/freeze` using another fresh write-data directory. Check both exit status and `HYPER_SPOILAGE` or `HYPER_FREEZE` log lines; the freeze scenario asserts age preservation, item count, source removal, and resumed aging; the native recipe probe asserts approximate output ages and the mixed-stack age.

Reproduce with `./poc/spoilage/run.ps1 -FactorioExe "<path to factorio.exe>"` (optional `-Scenario probe`); every run uses a new isolated directory. The freeze assertions were rerun successfully after being added.
