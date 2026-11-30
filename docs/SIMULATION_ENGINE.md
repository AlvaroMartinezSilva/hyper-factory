# Simulation design

A hybrid directed production graph is the current candidate: recipes are process nodes, typed material/energy stores are edges or buffers, SCCs expose recirculating groups. Deterministic discrete intervals advance actual state. Linear equations or LP can validate feasible steady-state rates and planner imports, but a steady-state solution cannot establish startup inventory, output blockage, probability, transient power or fairness. Event scheduling can skip idle work but must wake correctly on boundary changes. SCC and hybrid choices require measured implementation costs.

Each step snapshots buffers and budgets; a deterministic ordered policy reserves finite inputs, power and output capacity, then commits only feasible production. Cycles cannot start from a steady-state solution without seed inventory. Residual work and fractional progress persist; do not round up production or carry unbacked credits. Product probabilities and correlated outputs need the game's precise semantics and deterministic RNG state; expected-value output is not equivalent to individual outcomes. Quality and spoilage need identity/age-aware state, not scalar item totals. Model catalysts explicitly; verify native productivity exceptions by recipe version.

Invariants: nonnegative stores; no result without paid ingredients, energy and available capacity; conserved item and fluid flows accounting for explicit recipe transformations, losses and random outcomes; no overdrawn energy; bounded buffers; same state and inputs produce the same state and outputs. A rigid equation treating all items as equal mass is not a valid conservation test; verify per-recipe stoichiometry plus ledger reconciliation. Define starvation and arbitration semantics explicitly and compare against native behavior.

A measured [Pyanodons Factory Planner export](POC_FP_PY.md) nets expected returned organisms against input and omits probabilities from the exported recipe reference. Do not execute those net rates as a recipe. Resolve gross native ingredients, all result distributions, ignored-productivity quantities and exact module/machine effects independently before compiling; fail closed if any cannot be resolved.

## Partial multi-step progress and parallel lines (ADR-007)

The compiled factory is a set of step processes connected by bounded buffers, not a single macro-recipe. Example: plates → gears → belts. If plates arrive for only half a gear batch, nothing runs. If enough arrive for gears but the belt step lacks a second input, the gear step still runs and its gears accumulate in the belt step's input buffer, up to that buffer's bound. Once that buffer is full the gear step stops (back-pressure), and the plates stay in the factory input instead of being consumed.

Update loop per factory, on a scheduled interval rather than every tick:
1. Snapshot input buffers, output space and energy budget.
2. Split steps into independent groups (connected components of the step graph; SCCs for cycles). Groups that share no buffer are evaluated independently. That is the "parallel lines": the same interval advances every line, and one line starving does not stall another.
3. Within a group, allocate shared inputs deterministically: proportional to each consumer's demand for the interval, remainder to a fixed step order. The same state always gives the same result, as multiplayer requires.
4. For each step, run as many whole crafts as inputs, energy and downstream buffer space allow. Unfinished progress is stored per step (the existing "residual work" rule) and resumes later; it never becomes an item early.
5. Commit all changes at once. Steps whose inputs did not change sleep until a buffer they read changes.

This replaces the single fixed-order loop in the [engine PoC](POC_ENGINE.md), which visited processes in array order and completed at most one batch each. The [timed-chain experiment](POC_TIMED_CHAIN.md) already showed per-step, energy-gated progress matching two native machines exactly under full power.
