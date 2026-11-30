---
title: Validate critical Factorio simulation boundaries
type: feature
created: 2026-11-30
status: in-progress
---

## Intent

Establish whether the required native boundary semantics can support a conservative compressed factory before implementing the full mod. Preserve the user's data and avoid changing their existing mods or saves. The user has delegated technical choices and does not want approval checkpoints.

## Tasks and acceptance

- [x] Locate the installed executable and version without changing game files.
- [x] Confirm a fixed entity prototype, blueprint tag round-trip and one real spoilage transition in an isolated scenario.
- [ ] Verify fluid transfer, temperature, flow constraints and blocked output with actual game behavior.
- [ ] Verify electric interface energy accounting, limited supply and generation.
- [ ] Import a populated Factory Planner plan and verify important semantics.
- [ ] Verify native versus simulated production on representative Py recipes, TURD and special entities; save/load and multiplayer.
- [ ] Decide a safe first vertical slice from observed behavior; reject unknown mechanics and retain exact component ownership.

Given a supported case, a test must record the exact game/mod versions, initial state and observed outcome. Given an unsupported case or missing evidence, documentation must not claim compatibility. Given incomplete gates, do not claim a playable full implementation.
