# Factory Planner export of a Py numal recipe

On 2026-11-30 this fixture ran Factorio 2.1.25 build 88022 with Factory Planner 2.1.22 and the pinned Pyanodons fixture from [POC_PY.md](POC_PY.md). Space Age was disabled for this mod combination. Every Py archive is verified against [versions.sha256](../poc/py/versions.sha256); the locally installed Factory Planner archive is checked against SHA-256 `007c343fa1ed0d32d58863774d05f64773fb8b05bc1a5eeb365af93a96d0a4c2`. The runner creates a new isolated directory, copies archives, and uses a separate configuration and write-data. It does not modify user mods, configuration or saves.

As in [POC_PLANNER_REAL.md](POC_PLANNER_REAL.md), a test-only helper injected into a copied Factory Planner archive constructs and solves a plan using its internal functions. The separate scenario obtains the solved plan through the public `fp-interface.export_current_factory` call. This is a real solver export, but not a UI-created plan and not a public plan-creation API. The test deliberately researches all technologies: it does not validate normal progression.

## Observed comparison

Assertions passed in the game at tick 11, including the following comparisons for `numal-mk02`:

| Field | Native prototype / actual item | Exported Factory Planner line |
|---|---|---|
| Recipe, machine, module | `numal-mk02`, `rc-mk01`, `numal` | Same names; one normal-quality numal module; 12,000 machines for target amount 1 |
| Time, machine speed, module slots | Recipe energy 30; machine base crafting speed 0.5; two slots | Simplified prototype references and machine count; these native parameters are not included in the exported recipe or machine reference |
| Numal module effects | Speed +1 and pollution +1 at normal quality | Module name, category, quality and count; effects are not included in its simplified reference |
| Ingredient amounts per native craft | 15 water barrels, 10 bedding, 5 guts, one caged mukmoux, two numal | Rates 3,000, 2,000, 1,000, 200 and 300 respectively; rates are planner values, not per-craft ingredient counts |
| Native results | One `numal-mk02` at independent probability 0.005; 15 barrels and one cage at probability 1; one numal at probability 0.5 with one ignored by productivity | Expected result amounts: one target, 3,000 barrels and 200 cages. The line has no numal output row and no per-product probabilities in its recipe reference. |

**Inference:** target 1 divided by 0.005 yields 200 expected crafts; gross numal input would be 400 and expected numal return 100, matching the exported net input of 300. This single fixture is consistent with that net-flow interpretation, but does not establish a general Factory Planner contract or prove actual discrete production semantics. In particular, expected net input cannot substitute for the gross stock needed before the craft or reproduce random outcomes, correlated events, productivity exceptions, or startup and blockage. The adapter must resolve exact recipe and module prototypes and validate their runtime semantics rather than treating solver rates as complete execution instructions.

Full export and native prototype records are in the ignored run log under `poc/fp-py/runs/`; preserve these files under the owner's data rule. No Py source code is redistributed in this PoC. No claim is made about Hyper Factory compatibility, simulation, electrical conservation, TURD changes, spoilage, physical beacon layout, other planner versions or multiplayer.

## Reproduction

Run `python poc/fp-py/run.py` on the configured Windows machine with all pinned archives installed. It preserves a new unique run and checks the process exit code, the test completion message and a scenario-specific assertion marker. Inspect `write-data/factorio-current.log` for `HYPER_FP_PY_EXPORT`, `HYPER_FP_PY_NATIVE` and `HYPER_FP_PY_ASSERTIONS`. The test deliberately creates no output in the user's normal Factorio data directory.

References: [Factory Planner data interface](https://github.com/ClaudeMetz/FactoryPlanner/blob/master/data-interface.md), [Pyanodons numal recipes](https://github.com/pyanodon/pyalternativeenergy/blob/master/prototypes/recipes/numal/recipes-numal.lua), [numal module definition](https://github.com/pyanodon/pyalternativeenergy/blob/master/prototypes/items/items.lua), and [Factorio LuaRecipePrototype](https://lua-api.factorio.com/latest/classes/LuaRecipePrototype.html). Upstream branch contents can differ from installed release archives; the measured native runtime prototype data is the evidence for the values above.
