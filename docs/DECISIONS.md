# Decision record

## ADR-001: Independent engine, provisional (2026-11-30)

Choose a new engine and adapter boundaries for the initial PoCs, rather than a Super Factory fork. Super Factory is an important comparator, but its own documented exclusions include probabilistic outputs, spoilage, generation and Py beacon constraints that overlap with core requirements. A fork may be reconsidered after inspecting the exact release and measuring its architecture. MIT licenses may permit reuse under conditions, but compatibility and maintenance require a file-level review; no third-party implementation has been copied. Py portal licenses are restrictive and do not establish permission to redistribute derivative source. Performance superiority remains unproven.

## ADR-002: Fail closed (2026-11-30)

Unknown recipes, scripted behaviors, metadata or source schema must produce actionable unsupported errors rather than approximate silently. Any intentional approximate mode needs explicit product policy and clearly scoped disclosure.

## ADR-003: Validate before full implementation (2026-11-30)

Fixed prototype ports, actual energy accounting, fluid temperature, planner export fidelity and deterministic persistence are gates. Pure modeling alone cannot establish Factorio runtime behavior.

## Pending product decisions

- Exact versus explicitly opt-in statistical equivalence for random outputs and update interval / observable latency.
- Whether a single visible building with a bounded number of hidden/native port and power helpers satisfies the goal.
- Construction escrow, return of original components on edit/removal and default compression surcharge.
- Initial release boundary: supported Py versions, Space Age and quality/spoilage settings, selection versus planner import priority.
- Resource contention fairness, circuit controls, and handling existing factory contents when reconfiguring.

## ADR-004: User delegated ordinary product choices (2026-11-30)

Prefer discrete native behavior over undisclosed averages; permit bounded helper entities where the game requires them, with entity counts measured; default to conservative resource and construction accounting with configurable surcharge. These are working choices, not claims that the APIs can reproduce all mechanics.

## ADR-005: Freeze spoilage inside the compressed machine (2026-11-30)

The user explicitly chooses to freeze item spoilage while items reside in the machine. Preserve each stack's age at entry, and resume aging from that age on exit; do not renew freshness or alter outside items. This intentionally differs from native time passage while stored. Validate actual Factorio behavior, stack merging, blueprint/removal, save/load, determinism and cost before supporting it. If an API cannot implement this safely, reject the case rather than silently lose or duplicate items. This decision does not waive conservation or the other feasibility gates.

## ADR-006: Runtime census is the Py acceptance gate (2026-11-30)

The user explicitly asked that no Py recipe that depends on modules or other special mechanics be missed. Instead of sampled fixtures, a [census](PY_MODULE_CENSUS.md) of all final runtime prototypes classifies every recipe by mechanic. The compiler rejects any flagged mechanic until a native-versus-compressed fixture for it passes. The census is rerun and diffed on every Py, setting or DLC change. Module speed, eligibility and productivity are computed from the final prototypes (effect receiver, recipe and machine categories, allowed effects), never from fixed tables.

## ADR-007: Partial progress per step, independent lines in parallel (2026-11-30)

Proposed by the user. A compressed factory is not all-or-nothing. Each step of the chain is its own process with its own input and output buffers. When inputs arrive for only part of the chain, the steps that can run do run, and their intermediates stay stored in the next step's input buffer for later. Independent production lines (no shared buffer) advance in parallel within the same update; lines that compete for one shared input get a deterministic allocation (proportional to demand, with a fixed tie-break order), never "first in array wins".

Constraints, so this does not create free items:
- Only whole crafts are consumed and produced. A craft's progress is kept per step, as in native machines, and resumes when inputs return. No partial ingredient credit.
- Every internal buffer has a bound derived from the original machines (native machines stop accepting inputs at a limited multiple of the recipe). When a downstream buffer is full, the upstream step stops: back-pressure, as on a belt.
- Stored intermediates belong to the factory's escrow. Removing or editing the factory returns them like machines and modules. Spoilable ones stay frozen (ADR-005).
- The engine skips steps whose inputs did not change, and wakes them when a buffer changes (event-driven), so stored partial work costs no UPS while idle.

