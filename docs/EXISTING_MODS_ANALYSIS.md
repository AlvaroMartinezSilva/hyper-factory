# Existing projects

Status: preliminary source and upstream-claims review, not an exhaustive code audit or a benchmark. Git checkouts and revisions are listed in the [manifest](../research/SOURCES.md).

| Project | Evidence and relevance | License / limitation |
|---|---|---|
| [Super Factory](https://mods.factorio.com/mod/super-factory) | Closest batch-based comparator, based on Magic Huts; claims partial Py support. Its own description excludes spoilage, quality changes, probabilistic results, fluid/heat fuels and net generation. FAQ restricts Py beacons. | Portal says MIT; no source repository URL. Installed 1.0.2 archive obtained and partially inspected; a full audit remains. A fork inherits unresolved design constraints. |
| [Magic Huts](https://mods.factorio.com/mod/magic-huts) | Local `mods_2.1/031_magic-huts` source uses helper entities and fixed prototype fluidboxes; useful interface reference. | MIT per portal; check exact release. Helper entities and hidden circuitry still cost something. |
| [Mega Pack Factory](https://mods.factorio.com/mod/MegaPackFactory) | Upstream describes measuring flows from an existing area; historical Factorio 1.1 design. Average historical flow does not establish conservation under future starvation or backpressure. | Portal declares Unlicense; archive and runtime behavior not audited. |
| [Factorissimo 3](https://mods.factorio.com/mod/factorissimo-2-notnotmelon) | Interior entities remain active; useful boundary and blueprint comparison, not the desired aggregation. | MIT per portal; upstream repository cloned; detailed audit pending. |
| [Omnicompression](https://mods.factorio.com/mod/omnimatter_compression) | Alternative compressed recipes/items rather than arbitrary factory execution; inspect upstream repository before inferring semantics. | LGPL-3.0 per portal; check file-level terms. |
| [Factory Planner](https://github.com/ClaudeMetz/FactoryPlanner) | Solver and nested planning; local source exposes `fp-interface.export_current_factory`; exported table format undocumented. | MIT; independent adapter with pinned contract and fixtures. |
| [Helmod](https://github.com/Helfima/helmod) | Local source exposes `helmod_interface.get_models` and `get_recipe`; hierarchical planner representation. | MIT; integration not tested. |
| [Factory Modeller](https://mods.factorio.com/mod/factory-modeller) | Graph-based comparison and planner; upstream describes quality, productivity research, heat and inserter electricity limitations. | MIT per portal; source repository cloned; detailed audit pending. |

Decision is provisional independent engine, informed by designs, with no copied upstream implementation until licenses and release mapping are reviewed. MIT permits reuse under its conditions; LGPL and Py terms require separate analysis; an API call is not a license to copy assets or implementation. No legal conclusion is asserted.

## Super Factory released source and research support

The locally installed 1.0.2 ZIP was inspected (checksum in the source manifest). Its `control.lua` handles `on_research_finished` and `on_research_reversed` to revalidate affected plans; this is not the same as a compressed laboratory producing research. `scripts/plan.lua` rejects spoilable materials, and `scripts/direct-modules.lua` rejects spoilable modules. Factory Planner's cloned source already generates synthetic research recipes and intentional spoilage recipes, so planner representation exists; that does not make Super Factory's runtime able to simulate either. The portal provides no upstream source URL. Public GitHub repository and code searches did not locate the author repository or an existing contribution; this search is not proof none exists. An upstream MR cannot be targeted until the actual repository is identified.
