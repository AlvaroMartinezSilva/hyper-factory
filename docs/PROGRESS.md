# Progress and handoff

## 2026-11-30: discovery and initial research

Created independent T3 Code project `Hyper Factory` at `C:\Users\alvar\.t3\projects\hyper-factory`, with a Git repository. Parallel research covered similar mods, Py and Factorio APIs. Downloaded upstream Git sources for FP, Helmod, Magic Huts, Omnimatter and the official Py modules; revisions are in [SOURCES.md](../research/SOURCES.md). Checked planner interface implementation and Magic Huts helpers. Portal metadata was queried for versions and licenses. No third-party code was copied into the project.

Factorio and Lua commands are absent from PATH; two common Windows Factorio installation locations did not exist. This does not prove the game is absent elsewhere. No in-game PoC, benchmark, multiplayer test, release-source audit or comprehensive Py behavior audit has run. Do not mark any compatibility as supported. Super Factory has no source URL in portal metadata; downloadable archive and its exact implementation remain to inspect. Factorissimo 3 and Factory Modeller repositories were subsequently downloaded; both still need a detailed audit.

Next: locate a licensed Factorio 2.1 executable and mod set; pin versions and checksums. Run the six [critical PoCs](FACTORIO_API_LIMITATIONS.md), inspect upstream open issues with dates and source code, collect representative Py fixtures, complete matrix, then revisit ADR-001. Obtain product decisions in DECISIONS.md. Save all test evidence and resume from this file; preserve ignored research checkouts and all user data.

## 2026-11-30: isolated Factorio experiments

Located installed Factorio 2.1.25 build 88022 with Space Age, Factory Planner 2.1.22, Super Factory 1.0.2 and Py archives. Used isolated configurations, separate mod directories and new test data, not user saves. [Entity and spoilage](POC_ENTITY_SPOILAGE.md), [fluids](POC_FLUID.md), [electricity](POC_ENERGY.md) and [planner availability](POC_PLANNER.md) scenarios passed with the precise limited coverage in each report. Notably Factorio 2.1 removed the old `LuaEntity.fluidbox` API; runtime electric units and generation need further experiments. FP export of an actual plan remains untested.

Inspected the installed Super Factory 1.0.2 archive (SHA-256 `a71800119b6fa14dd22e6cc5ab285b735b230c99cc2f18661b586aa4af68c3d4`). It already reacts to research changes; its plan validation rejects spoilable ingredients and products. Portal metadata gives no source repository; GitHub repository and code searches did not identify one, so an upstream MR cannot yet be targeted. Search is not proof no repository exists. Continue investigation before proposing or publishing any change.

The user delegated product decisions: prefer native discrete mechanics and conservative accounting; use a bounded number of helper entities if necessary; reasonable construction costs should be configurable. Avoid prompting for ordinary choices. No full implementation or complete compatibility claim should precede the remaining gates in SPEC_FEASIBILITY.md.

User clarified that spoilage must be frozen inside the machine, retaining entry age when leaving; see ADR-005. Investigate actual implementation and test no freshening, duplication or loss.

Additional isolated experiments: [spoilage freeze](POC_SPOILAGE.md) held a stack at its entry age for 400 ticks and resumed aging afterwards; native merges average ages, so transfer semantics are critical. [Native laboratories](POC_RESEARCH_LAB.md) progressed real research with and without productivity modules, but were supplied artificial test energy. The [Py fixture](POC_PY.md) loaded 12,802 recipes with its pinned mod set; this establishes loading only. Its installed dependency `cargo-bays-and-unloaders` required Space Age disabled for that fixture, not necessarily every Py configuration.

Factory Planner source already includes research pseudo-recipes; inspect the exact installed release and an actual exported plan before designing a lab adapter. The user asked for a contribution to Super Factory, but the portal has no source URL and public repository/code searches found no target. Do not present an MR as created. An isolated branch or patch can be prepared after a safe implementation is validated.

A first [standalone Lua graph experiment](POC_ENGINE.md) passed scenario assertions for energy and material budgets, blocked outputs and seeded/unseeded cycles in Factorio. It is not a playable mod, does not resolve game recipes, and cannot establish native equivalence or performance. The freeze scenario was augmented with explicit assertions and rerun successfully.

A real Py TURD experiment demonstrated both machine recipe replacement and whole entity replacement, with repeated matching results; see [POC_TURD.md](POC_TURD.md). Static source inspection identified recipe-level module category restrictions and products excluded from productivity in Py numal recipes, plus machine-specific module category/effect rules. These require explicit validation against final runtime prototypes, not generic multipliers; see [compatibility matrix](PYANODONS_COMPATIBILITY.md).

Review found and fixed potential false-positive planner test runners: both now require Factorio's success marker and the expected scenario marker. The experimental engine rejects sparse or non-array process lists; its revised scenario passed. Runners for engine, energy, lab, fluids, entity and spoilage create fresh isolated paths, preserving prior artifacts. Planner fixtures were rerun successfully after the runner fix.

The [Py module fixture](POC_PY_MODULES.md) confirmed a real module-restricted numal recipe and ran one production cycle with returned containers. Power was injected, and no statistical or compressed-machine result is claimed. [Factory Planner real exports](POC_PLANNER_REAL.md) now cover simple and vanilla module/beacon plans, but not a Py plan; tests use an injected setup helper in an isolated copy and the public export API.

A [save/load test](POC_TURD_PERSISTENCE.md) confirmed two specific TURD selections, recipe change and hidden beacon module survive loading in a new process. [A strict FP adapter experiment](POC_FP_ADAPTER.md) parses a narrow vanilla export and rejects several unsupported fields, but must never drive production or costs yet. [Energy units](POC_ENERGY_UNITS.md) were measured in joules per tick; observed runtime flow limits did not constrain a network as expected and remain unresolved. Py module and spoilage scenarios were strengthened after review and rerun successfully.
