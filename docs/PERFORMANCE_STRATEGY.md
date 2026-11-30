# Performance strategy

Goal: fewer active native machines with correct observable behavior. UPS gains are hypotheses, not measured facts. Aggregate equivalent operations where semantic and rounding effects permit, compile once, cache immutable descriptors, partition dirty state, wake blocked chains when inputs, capacity or power change, and distribute work deterministically. Bound per-tick work and latency; a 60-second batch cannot automatically preserve native transient behavior. Track actual native helper entities and active Lua operations, memory, save size and migration time.

Benchmark equivalent workloads: 100, 1,000, 10,000 and 100,000 native machines and 1,000 compressed factories; run vanilla, Hyper Factory and Super Factory, plus other viable alternatives. Pin Factorio executable/build, CPU, OS, mods and checksums, startup state, input/output/power conditions, warmup and ticks; use identical workloads and repeated trials. Capture update time distribution, average and tail, UPS when meaningful, script timing, entities and correctness of outputs. Include idle, starvation, blocked output, cycles and Py cases. Never extrapolate an unrun 100,000 case into a result; record infeasible cases and hardware constraints.

## Measured benchmark, 0.1.0 (2026-11-30)

Machine: development PC, Factorio 2.1.25, base game only. Command: `python tests/run_bench.py`.

Method:
- `helpers.create_profiler()` measures wall time over ticks 300â€“1500 and divides by 1200.
- This covers the whole game update in test mode, not only Lua.
- Each case is one run, executed one after another, never in parallel.
- Noise between identical runs was about Â±0.1 ms/tick.
- Every cell is an assembling-machine-2 making gears, with an infinity chest, an inserter in, an inserter out and a voiding infinity chest.
- Hyper cases compile one real machine and scale its plan to N/F machines per factory. Each factory is fed by 2 inserters and emptied by 1.

| Case | Entities | ms/tick | Gears in 1600 ticks |
|---|---:|---:|---:|
| empty map | 0 | 0.45 | 0 |
| native 100 machines | 540 | 0.51 | 3,000 |
| native 1,000 machines | 5,260 | 0.60 | 29,186 |
| native 10,000 machines | 52,320 | 3.87 | 300,000 |
| 1 factory = 100 machines | 32 | 0.35 | 60 |
| 1 factory = 1,000 machines | 32 | 0.35 | 60 |
| 1 factory = 10,000 machines | 32 | 0.35 | 58 |
| 1 factory = 100,000 machines | 32 | 0.36 | 0 (see below) |
| 100 factories = 100,000 machines | 2,397 | 0.50 | 5,914 |
| 1,000 factories = 100,000 machines | 23,783 | 1.38 | 60,600 |

Reading:
- **Measured:** 10,000 native machines cost about 3.4 ms/tick over the empty map. One factory simulating 10,000 or 100,000 machines is indistinguishable from the empty map within noise. The engine cost does not grow with the number of machines inside a factory.
- **Measured:** 1,000 factories cost about 0.9 ms/tick over the empty map. That includes their 3,000 inserters and 2,000 infinity chests; the factory script alone was not isolated.
- **Throughput is not equal in the hyper cases.** Each factory is limited by its 2 feeding inserters (about 60 gears per 1,600 ticks). Real use needs belts or more inserters on the ports. These rows measure cost, not output.
- `1 factory = 100,000 machines` made 0 gears because the test power supply cannot provide its 15 GW nominal draw plus 500 MW of drain. The factory correctly stops while the drain is unpaid. This is a bench limit, not a game result.
- **Not measured:** 100,000 native machines. Linear extrapolation from the 10,000 case gives roughly 35â€“40 ms/tick (**estimated**, under 30 UPS).
- **Not measured:** Pyanodons chains or real belts.
