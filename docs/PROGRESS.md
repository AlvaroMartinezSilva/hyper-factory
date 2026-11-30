# Progress and handoff

## 2026-11-30: discovery and initial research

Created independent T3 Code project `Hyper Factory` at `C:\Users\alvar\.t3\projects\hyper-factory`, with a Git repository. Parallel research covered similar mods, Py and Factorio APIs. Downloaded upstream Git sources for FP, Helmod, Magic Huts, Omnimatter and the official Py modules; revisions are in [SOURCES.md](../research/SOURCES.md). Checked planner interface implementation and Magic Huts helpers. Portal metadata was queried for versions and licenses. No third-party code was copied into the project.

Factorio and Lua commands are absent from PATH; two common Windows Factorio installation locations did not exist. This does not prove the game is absent elsewhere. No in-game PoC, benchmark, multiplayer test, release-source audit or comprehensive Py behavior audit has run. Do not mark any compatibility as supported. Super Factory has no source URL in portal metadata; downloadable archive and its exact implementation remain to inspect. Factorissimo 3 and Factory Modeller repositories were subsequently downloaded; both still need a detailed audit.

Next: locate a licensed Factorio 2.1 executable and mod set; pin versions and checksums. Run the six [critical PoCs](FACTORIO_API_LIMITATIONS.md), inspect upstream open issues with dates and source code, collect representative Py fixtures, complete matrix, then revisit ADR-001. Obtain product decisions in DECISIONS.md. Save all test evidence and resume from this file; preserve ignored research checkouts and all user data.
