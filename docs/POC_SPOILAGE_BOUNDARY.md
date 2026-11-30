# Spoilage boundary experiment with real entity inventories

Executed 2026-11-30 on Factorio 2.1.25 build 88022 with Space Age in an isolated mod, config and write-data directory. The [scenario](../poc/spoilage-boundary/mod/scenarios/boundary-v3/control.lua) creates real steel chests on a disposable test map and transfers stacks through `LuaItemStack.transfer_stack`. It does not touch user saves or installed mods. No native inserter was used.

## Setup and verified result

At tick 0 the script places two independent stacks of 10 `yumako-mash` into separate source chests and sets their spoil deadlines to tick 1 and tick 5 respectively. It transfers each whole stack into an empty holding chest, checks source emptiness, target count and unchanged spoil deadline. On ticks 1 through 5 it moves the held stack's `spoil_tick` forward exactly one tick, then asserts the item remains the same, count is 10, and the remaining time matches its starting one or five ticks. At tick 5 it transfers each whole stack to an empty exit chest and asserts all three chest inventories contain only the original 10 items in the exit, with unchanged type and spoil deadline. At tick 8 it asserts the one-tick item has become 10 spoilage, while the five-tick item remains yumako mash with its unchanged deadline of tick 10. Factorio reported `Test passed at tick 9`.

The initial version also modified `spoil_tick` at tick 0 and inadvertently granted one extra tick of freshness. The final v3 scenario skips tick 0; the earlier version and logs are retained. The final assertions verify exact remaining tick counts during this fixture, not general behavior under every engine event ordering.

## Remaining block on a production guarantee

This experiment covers only whole-stack script transfers between empty entity inventories, performed at scenario-defined ticks. It does not establish safety for an inserter delivering near expiry before this mod's handler, full or partially filled inventories, mixed-age merging, partial transfers, multiple qualities, simultaneous consumers, transitions across save/load, multiplayer or interactions with other mods. A single event order cannot prove all boundary cases. Per-stack per-tick writes also have unmeasured cost. Until those cases and tick ordering are demonstrated, **do not claim a general no-loss/no-duplication or frozen-spoilage implementation**. In particular, scripts must reconcile actual moved amounts and preserve item identity and age; they must never clear a source after a partial or failed insertion.

## Reproduction

Run `./poc/spoilage-boundary/run-v3.ps1 -FactorioExe "<path to factorio.exe>"` from PowerShell. Each run creates a fresh GUID-named isolated directory, never cleans old results, and checks both process status and the test-passed marker. The successful observed output is under ignored `poc/spoilage-boundary/runs/17a0987e-cd2d-48c8-8d51-ed0ba1345121/`. Preserve these runtime logs under the owner's data rule.
