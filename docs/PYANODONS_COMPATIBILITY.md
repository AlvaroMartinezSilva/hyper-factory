# Pyanodons compatibility matrix

All entries are **unverified / unsupported in Hyper Factory**, which is not yet implemented. ?Candidate? indicates an investigative path, not working support. Snapshot of [official modpack dependencies](https://mods.factorio.com/mod/pymodpack/dependencies): Alien Life, Alternative Energy, Coal Processing, Fusion Energy, High Tech, Industry, Petroleum Handling, Post Processing and Raw Ores, plus graphics packs. Versions, settings and DLC must be pinned; [Alien Life](https://mods.factorio.com/mod/pyalienlife) and [Alternative Energy](https://mods.factorio.com/mod/pyalternativeenergy) include scripted mechanics.

| Capability / modules | Present status | Technical risk and candidate solution | Relative cost |
|---|---|---|---|
| Standard recipes across all nine | Unsupported; candidate | Extract final prototypes, exact machines and tech; compare fixtures per module. | High |
| Cycles, catalysts, byproducts / Alien Life, Raw Ores | Unsupported; candidate | Explicit buffers and SCC scheduling with seed inventory and blocking; compare native. | High |
| TURD and dynamic recipes / Alien Life | Unsupported; candidate | Runtime mutations and selected upgrades require invalidation and recompile; [TURD source](https://github.com/pyanodon/pyalienlife/blob/master/scripts/turd/turd.lua). Do not assume initial prototypes suffice. | High |
| Biological and scripted machines / Alien Life and others | Unsupported; potentially incompatible until modeled | Arbitrary script state and event side effects may not be observable or reproducible. Versioned bespoke adapters, or reject. | Very high |
| Beacon coverage / Alternative Energy | Unsupported; candidate | Coverage, module and geometry rules must be encoded exactly; Super Factory's [FAQ](https://mods.factorio.com/mod/super-factory/faq) explicitly documents limitations. | High |
| Wind (Py `hawt-turbine`), solar / Alternative Energy | Supported in design (0.7.0), Py comparison pending | Py wind turbines are solar-panel prototypes whose output is scaled by the `py-wind-speed` surface property, so the solar model reads them. Compared against vanilla solar only; the `pypower` scenario is not written yet. | High |
| Tidal, thermal, microwave, SUT, fusion / Alternative Energy, Fusion | Rejected with a message | Output is scripted (electric-energy-interface) or depends on tiles; native parity unproven. | Very high |
| Fluid temperature and fuels / Petroleum, Coal, Fusion | Unsupported; candidate | Preserve fluid identity, temperature, heat and fuel returns; port and network constraints. | High |
| Spoilage, quality, correlated probabilities | Unsupported; candidate | Preserve item metadata and joint distributions; test settings and DLC combinations. | Very high |
| Post-processing changes / Post Processing | Unsupported; candidate | Resolve final modded prototypes and invalidate on configuration changes, not intermediate recipes. | High |

Portal lists CC BY-NC-ND 4.0 for the inspected Py modules; see each release and repository license before any reuse or redistribution. Local source checkouts are for inspection, not bundled code. [Alternative Energy changelog](https://mods.factorio.com/mod/pyalternativeenergy/changelog) records changing energy and recipe mechanics. The matrix must evolve from source inspection to reproducible native-versus-compressed behavioral evidence per release.

## Module- and recipe-dependent fixtures

The user explicitly prioritizes these interactions. Inspection of the pinned upstream sources identified concrete fixtures; they are not yet validated in-game and may vary by release and settings:

- [Numal recipes](https://github.com/pyanodon/pyalternativeenergy/blob/2209166ec087cc500cba2a354bbb3700b4683f91/prototypes/recipes/numal/recipes-numal-modules.lua) specify allowed module categories, product probabilities and `ignored_by_productivity` quantities. Test permitted and forbidden modules, overlapping productivity exclusions, actual output distributions and returned organisms.
- [Alien Life machine restrictions](https://github.com/pyanodon/pyalienlife/blob/fa5200aefb419bf1ac55832e3ca0d0b2ef0e116f/prototypes/module-restrictions.lua) assign machine-specific allowed module categories; [bio-reactor](https://github.com/pyanodon/pyalienlife/blob/fa5200aefb419bf1ac55832e3ca0d0b2ef0e116f/prototypes/buildings/bio-reactor.lua) has its own slots, effects, categories and crafting categories. Test each layer of recipe, machine, slot, module and beacon validity, including quality.
- [Antimony drill](https://github.com/pyanodon/pyalternativeenergy/blob/2209166ec087cc500cba2a354bbb3700b4683f91/prototypes/buildings/antimony-drill.lua) adjusts consumption effects and slots; the energy model must read final prototype values and verify actual in-game behavior rather than assume vanilla factors.
- TURD can modify active recipes and replace entire entities, as shown in [the executed TURD experiment](POC_TURD.md). Re-evaluate the exact installed module set, productivity, allowed effects, upgrades and plan validity after every relevant change.

A machine loading successfully is not evidence these effects are modeled. Compilation must reject combinations whose final effects, script behavior or cost cannot be established; a missing module is never treated as present. Native-versus-compressed fixtures and lossless inventory ownership remain mandatory.

The [executed module fixture](POC_PY_MODULES.md) confirms `numal-mk02` in a real `rc-mk01`: `numal` is accepted, a speed module rejected, and the biological module raised observed crafting speed from 0.00005 to 0.5. One craft returned barrels and a cage. Power was supplied artificially; a single probabilistic outcome is not validation of the distribution. These observations are requirements for a future adapter, not implemented compatibility.

## Full runtime census

The [module census](PY_MODULE_CENSUS.md) enumerates every final runtime prototype of the pinned Py set, and its CSV is the acceptance list for the compiler:
- 1,278 recipes run only with a module: the speed comes entirely from the module.
- 396 restrict module categories at recipe level.
- 2,054 run on machines with Py-specific module categories.
- 2,012 exclude part of their output from productivity.
- 3,485 have probabilistic outputs.
- 910 are unlocked only by script.

Only 2,210 of the 12,802 recipes allow productivity at all. Each flag stays unsupported until a native fixture passes for that mechanic.
