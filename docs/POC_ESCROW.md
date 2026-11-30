# Equipment escrow proof of concept

This standalone Factorio scenario tests a **narrow custody mechanism**, not a playable mod or a complete entity lifecycle. It holds exactly one stack of two normal-quality `assembling-machine-1` items in an independent script inventory. Reservation and return use `LuaItemStack.swap_stack` to move the complete stack into an empty slot; no item copies are constructed during either transfer. A return is attempted only into an empty, unbarred compatible slot. If none exists or the destination is invalid, the escrow inventory remains available for a later retry.

## Executed assertions

On 2026-11-30, the isolated scenario passed on Factorio 2.1.25 build 88022. It checked:

- Invalid source slot is rejected and the two machines remain at source.
- Successful reservation leaves zero machines in the source and two in escrow.
- An actually full one-slot inventory, a barred chest and an invalidated inventory reject return without changing the escrow.
- The scenario destroys its synthetic source chest, then verifies that its separate script inventory still contains the two machines. It subsequently returns them to another chest when space is available.
- A repeated return is rejected and the destination still contains exactly two machines. A separate stop-like path reserves and returns the same two machines to an empty inventory.

These are synchronous assertions on a fixed vanilla item and state; the scenario does not prove that every possible failure leaves every kind of equipment intact. The game test used only freshly created synthetic entities and isolated write-data.

## Lifecycle and failure limits

The helper is separate from the [vertical accounting demonstration](POC_VERTICAL_SLICE.md). It is **not wired to its placement, stop, mining or removal events** and does not intercept player mining, destruction, script-raised removal, blueprint construction, force or surface changes. The test only destroys an otherwise empty synthetic source while holding a local escrow reference during the same callback; that is not an implemented removal workflow. There is no user interface for recovering a blocked return or guaranteeing that a destination remains accessible. A real integration must retain the escrow in persistent state when a destination is full, expose a recoverable path, and prevent cleanup from destroying the only copy.

`game.create_inventory` and one native `swap_stack` operation per transition are used under a single synchronous event. No claim is made for forced termination between operations, unexpected Lua errors, save/load, migrations, multiplayer, existing mixed stacks, inventory filters beyond the tested cases, different equipment types, tags or qualities. Exact metadata, conditional upgrades, capacity across several stacks and atomic return to a partially occupied destination remain to be designed and tested. The PoC does not return items to the ground or silently discard them. It must not be used on user saves.

## Reproduction

Run `python poc/escrow/run.py probe` on this machine. A new unique ignored run directory and Factorio write-data path are created for each invocation; the runner checks the process status, `Test passed` and `HYPER_ESCROW assertions passed`. Logs remain in `poc/escrow/runs/` and are subject to the owner's archive-and-verify rule. No user save or user mod directory is opened.

Reference: [LuaItemStack.swap_stack](https://lua-api.factorio.com/latest/classes/LuaItemStack.html#swap_stack), [LuaInventory](https://lua-api.factorio.com/latest/classes/LuaInventory.html).
