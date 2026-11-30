# Factorio API limitations and experiments

[Data lifecycle](https://lua-api.factorio.com/latest/auxiliary/data-lifecycle.html): prototypes are constructed during data stage, before runtime. A player-defined design cannot create a new prototype dynamically at runtime. Candidate: fixed prototypes, persistent design state and bounded helper entities; validate entity count and lifecycle in-game. [FluidBox](https://lua-api.factorio.com/latest/types/FluidBox.html) port definitions are prototype-bound; arbitrary numbers and locations of ports cannot be assumed. The user-facing single building may require helper entities, which must be disclosed and counted.

[Electric interface](https://lua-api.factorio.com/latest/prototypes/ElectricEnergyInterfacePrototype.html) and [LuaEntity](https://lua-api.factorio.com/latest/classes/LuaEntity.html#power_usage) expose controls, but observing power usage alone does not establish correct partial-power, accumulation, priorities and generation behavior. [Fluid](https://lua-api.factorio.com/latest/concepts/Fluid.html) contains temperature; mixing, rounding and throughput must be measured. Inventories report actual inserted/removed quantities: [LuaInventory](https://lua-api.factorio.com/latest/classes/LuaInventory.html). Quality and spoilage metadata require stack-aware treatment: [LuaItemStack](https://lua-api.factorio.com/latest/classes/LuaItemStack.html).

[LuaBootstrap](https://lua-api.factorio.com/latest/classes/LuaBootstrap.html) documents lifecycle restrictions, `on_nth_tick` and test completion. Deterministic execution, migrations and multiplayer need direct tests; `on_load` cannot mutate persistent state or access game. Remote planner APIs are optional and have version-dependent contracts. No universal API guarantees that arbitrary third-party scripted behaviors can be reproduced: model known behavior through versioned adapters or reject it explicitly.

## Blocking PoCs

1. Fixed building and helper ports: placement, removal, ghost/revival, blueprint copy, rotation, surface and force; no orphan or duplicated items.
2. Energy: load, blackout, partial supply, production and charging, accounting for tick ordering and network priority.
3. Fluid: actual transfer under full outputs, exact temperature and mixed-temperature behavior; fixed port count.
4. Export FP and Helmod plans, preserve machine/recipe/modules/beacons/quality and cycles, detect unavailable interface and unknown schema.
5. Save/reload, configuration migration and two-peer deterministic replay with identical state and checksums.
6. Py TURD changes, a scripted entity, large beacon and spoilage fixture against native behavior.

Record executable build, mod checksums, commands, saves, expected and observed behavior, including failures. None has run yet.

## Factorio 2.1 correction (observed)

The former `LuaEntity.fluidbox` / `LuaFluidBox` runtime API is removed in 2.1; use the current entity fluid methods and check actual return records. See [the executed fluid experiment](POC_FLUID.md). Do not rely on 2.0 examples. The electric experiment shows that runtime setting units require careful verification before drawing conclusions; see [energy results](POC_ENERGY.md).
