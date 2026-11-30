# Testing strategy

Unit-test graph construction, SCC cycles, reservation, partial steps, recipes, rounding, fuel, energy and metadata. Property-based tests should verify nonnegative stores, conservation against a stoichiometric ledger, bounded outputs and deterministic replay under randomized starvation and blockage. Include exploit and adversarial cases, save/load, schema migrations and blueprint ownership/duplication.

Use a pinned Factorio executable and isolated mod directory with checksummed versions and repeatable fixtures. Integration scenarios compare each native setup with its compressed counterpart across initial state, blocked output, brownouts, altered tech and save/reload; include Py TURD, large beacons, scripted machines, spoilage and energy environments. Exercise two actual multiplayer peers, reconnect and identical checksums. Capture versioned planner exports with cycles, quality and missing dependencies; reject schema drift.

Run performance protocol in [PERFORMANCE_STRATEGY.md](PERFORMANCE_STRATEGY.md), not synthetic arithmetic alone. Factorio [LuaBootstrap](https://lua-api.factorio.com/latest/classes/LuaBootstrap.html) documents scenario test support. Record commands and actual evidence; no integration, migration, multiplayer or benchmark test has run. Runtime path and licensing/access must be established before these can execute.
