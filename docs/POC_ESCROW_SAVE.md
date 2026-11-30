# Escrow save/load proof of concept

Executed 2026-11-30 with Factorio 2.1.25 build 88022, base only (Space Age disabled). Reproduce with `python poc/escrow-save/run.py`.

## What it does

An isolated, non-public headless server loads the `persist` scenario. At tick 2 it moves one stack of two normal `assembling-machine-1` from a chest into a script inventory created with `game.create_inventory` (the [escrow](../poc/escrow-save/mod/escrow.lua)), fills and bars the destination chest so any return is blocked, stores the references in `storage` and calls `game.server_save`. The runner waits for Factorio's `Saving finished`, stops only the server it started, then loads that save in a new `--test-save` process.

## Result

After the reload, the escrow inventory still held 2 machines, the source 0 and the destination 0. A return into the blocked chest was refused (`full`) and kept the 2 machines. After clearing the bar, the return moved exactly 2 machines and destroyed the escrow inventory; a second return was refused (`no-escrow`) with no duplicate. `Test passed at tick 4`.

Note that the earlier attempt using `game.auto_save` from `--test-scenario` never produced a save (same finding as [POC_TURD_PERSISTENCE.md](POC_TURD_PERSISTENCE.md)); the server route is the only one used for persistence evidence.

## Scope

This proves that a script inventory referenced from `storage` survives a real save and load with its contents, for one stack of one item type in one force. It does not cover removal of the compressed entity, mined/destroyed events, crash recovery between the swap and the save, mod updates or migrations, multiple stacks, quality, spoilage, or multiplayer. Runs are kept under the ignored `poc/escrow-save/runs/`.
