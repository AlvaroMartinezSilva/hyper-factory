# Pyanodons compatibility matrix

All entries are **unverified / unsupported in Hyper Factory**, which is not yet implemented. ?Candidate? indicates an investigative path, not working support. Snapshot of [official modpack dependencies](https://mods.factorio.com/mod/pymodpack/dependencies): Alien Life, Alternative Energy, Coal Processing, Fusion Energy, High Tech, Industry, Petroleum Handling, Post Processing and Raw Ores, plus graphics packs. Versions, settings and DLC must be pinned; [Alien Life](https://mods.factorio.com/mod/pyalienlife) and [Alternative Energy](https://mods.factorio.com/mod/pyalternativeenergy) include scripted mechanics.

| Capability / modules | Present status | Technical risk and candidate solution | Relative cost |
|---|---|---|---|
| Standard recipes across all nine | Unsupported; candidate | Extract final prototypes, exact machines and tech; compare fixtures per module. | High |
| Cycles, catalysts, byproducts / Alien Life, Raw Ores | Unsupported; candidate | Explicit buffers and SCC scheduling with seed inventory and blocking; compare native. | High |
| TURD and dynamic recipes / Alien Life | Unsupported; candidate | Runtime mutations and selected upgrades require invalidation and recompile; [TURD source](https://github.com/pyanodon/pyalienlife/blob/master/scripts/turd/turd.lua). Do not assume initial prototypes suffice. | High |
| Biological and scripted machines / Alien Life and others | Unsupported; potentially incompatible until modeled | Arbitrary script state and event side effects may not be observable or reproducible. Versioned bespoke adapters, or reject. | Very high |
| Beacon coverage / Alternative Energy | Unsupported; candidate | Coverage, module and geometry rules must be encoded exactly; Super Factory's [FAQ](https://mods.factorio.com/mod/super-factory/faq) explicitly documents limitations. | High |
| Wind, tidal, solar, thermal / Alternative Energy, Fusion | Unsupported; candidate | Environment and time-sensitive sources; native electric/heat network parity unproven. | Very high |
| Fluid temperature and fuels / Petroleum, Coal, Fusion | Unsupported; candidate | Preserve fluid identity, temperature, heat and fuel returns; port and network constraints. | High |
| Spoilage, quality, correlated probabilities | Unsupported; candidate | Preserve item metadata and joint distributions; test settings and DLC combinations. | Very high |
| Post-processing changes / Post Processing | Unsupported; candidate | Resolve final modded prototypes and invalidate on configuration changes, not intermediate recipes. | High |

Portal lists CC BY-NC-ND 4.0 for the inspected Py modules; see each release and repository license before any reuse or redistribution. Local source checkouts are for inspection, not bundled code. [Alternative Energy changelog](https://mods.factorio.com/mod/pyalternativeenergy/changelog) records changing energy and recipe mechanics. The matrix must evolve from source inspection to reproducible native-versus-compressed behavioral evidence per release.
