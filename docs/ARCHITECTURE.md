# Architecture (provisional)

Planner adapters / design UI -> versioned canonical plan -> compiler and capability validation -> immutable production graph + mutable persistent state -> deterministic scheduler and domain engines -> transactional Factorio boundary. The canonical plan includes exact prototype IDs, qualities, machine counts, modules, beacon coverage, technologies, surface constraints, source schema version and costs. Preserve nested provenance; flatten only with cycle and resource checks.

Core simulation is independent of UI and game calls. Modules: graph compiler and SCC analysis; recipe resolver; conservative resource and storage ledger; scheduler; item, fluid, energy and heat domain ports; explicit versioned compatibility adapters; runtime entity lifecycle, persistence/migration, blueprints, circuit and statistics; instrumentation. Avoid one component per noun unless real boundaries justify it.

The boundary reads a stable snapshot, computes an ordered proposal and applies bounded transfers based on actual API results; any shortfall requires rollback or a conservative commit protocol. External inventory mutations can invalidate a proposal: exact atomic semantics and locking assumptions require PoC. Version and fingerprint compiled plans; revalidate technology, prototypes and adapter semantics after configuration changes. Unsupported nodes remain explicit errors, never silently approximated.

Single visible entity is a UX goal; Factorio may require a bounded number of native helper entities for ports and energy. Prove real count and multiplayer lifecycle before promising one engine entity. No production code exists yet.
