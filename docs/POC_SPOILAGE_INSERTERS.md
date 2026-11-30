# Native inserter and spoilage boundary experiment

Executed 2026-11-30 using Factorio 2.1.25 build 88022 with Space Age in an isolated mod, config and write-data directory. The [scenario](../poc/spoilage-inserters/mod/scenarios/inserters-v4/control.lua) builds two independent lines, each consisting of an input steel chest, native fast inserter, holding steel chest, native fast inserter and output steel chest. Script refills inserter electric buffers on every tick; this is artificial test power, not an energy accounting test. Each line starts with one yumako mash. The script advances `spoil_tick` by one only while the item is observed in the holding chest, once per tick, starting after tick 0. No user save or mod directory is modified.

## Observed event order and conservation

| Event | Deadline tick 10 | Deadline tick 500 |
|---|---|---|
| Input inserter holding the item | Tick 3, still yumako mash | Tick 3, still yumako mash |
| Item changes to spoilage | Tick 11, while in input inserter hand | Not observed |
| Holding chest first observed | Tick 15, one spoilage | Tick 15, one yumako mash; deadline moved from 500 to 501 |
| Output inserter holding it | Tick 16, one spoilage | Tick 16, yumako mash with deadline 501 |
| Output chest first observed | Tick 28, one spoilage | Tick 28, yumako mash with deadline 501 |

Every tick the scenario sums the stack count across the three chest slots and both inserter hands and asserts it remains one. At tick 30 it asserts the observed output item types, counts and surviving deadline; Factorio reported `Test passed at tick 241`. The near-expiry item spoiled **before entering** the frozen holding chest. The second stack was observed in the holding chest for one handler tick and received one tick of frozen lifetime; it continued aging while held by inserters and after exiting. This is consistent with the specific test policy: the boundary is the chest inventory. To freeze while an item is still in an inserter hand would require a separately defined policy and additional accounting; this result does not establish that it is possible or desirable.

The first scenario accidentally faced inserters away from the source and produced no transfers, yet its generic completion passed. It is retained as a failed experimental design. The v4 scenario corrects direction and asserts actual output, rather than treating script completion as proof of movement.

## Performance and limits

The fixture checks two lines once per tick, scans five stack locations per line for auditing, and in this run performed one `spoil_tick` write for the fresh item while it was inside the holding chest. It does not measure representative UPS, scaling, or scheduler overhead; the debug logging and small duration make elapsed runtime unsuitable as a benchmark. Real designs must profile storage size, tick scheduling, inserter activity and competition against an equivalent native baseline.

These observations do not cover simultaneous arrivals, long dwell times, stacks larger than one, multiple slots, different qualities, merging differently aged stacks, partial insertion, holding inventories that fill, blocked exits, other mods, save/load, multiplayer or all ordering possibilities. The count assertion sees only the five fixture locations and one slot in each chest. It is not proof of no loss or duplication in a general mod.

Run `./poc/spoilage-inserters/run-v4.ps1 -FactorioExe "<path to factorio.exe>"` to reproduce. Each run creates a fresh GUID-named directory; the passing recorded run is under ignored `poc/spoilage-inserters/runs/6d6ad3b9-6c7c-4534-9ac8-be2305070db0/`. Preserve runtime files under the owner's data rule.
