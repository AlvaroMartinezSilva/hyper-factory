# Recipe and machine prototype resolver PoC

This experiment follows the [Factory Planner + Pyanodons numal export](POC_FP_PY.md). It consists of a pure Lua [resolver](../poc/recipe-resolver/mod/resolver.lua), independent of Factorio and UI APIs, and a test scenario that obtains a real FP export, queries the corresponding native Factorio prototypes by name, and passes explicit descriptors to the resolver. It does not execute recipes or treat FP's net expected flows as craft inputs.

## Executed result

On 2026-11-30 the isolated Factorio 2.1.25 build 88022 scenario ran against Factory Planner 2.1.22 and the checksum-pinned Py mod set. It passed at tick 11. The solved line identified native `numal-mk02`, `rc-mk01` and one normal `numal` module. The resolver output preserves:

- Native recipe time 30 and five raw ingredient records, including **two numal** and 15 water barrels per craft.
- Four original product records: numal-mk02 independent probability 0.005; barrel and cage probability 1; numal independent probability 0.5 and `ignored_by_productivity=1`. Shared probability ranges and `affected_by_quality` flags are copied as present.
- Native machine crafting speed 0.5, two module slots and the full reported effect receiver. The latter includes `base_effect.speed=-1` and a lower speed-effect limit near -0.9999.
- One normal numal module and native effects `speed=1` and `pollution=1`.

The scenario compared the serialized resolved ingredients, products and effect receiver with the native prototype records and asserted these values. Five negative cases asserted rejection of nontrivial shared-probability ranges, fluid ingredients, unknown product fields, recipe-name mismatch and a different module. Factorio reported the scenario marker and `Test passed at tick 11`.

## Safety and scope

The resolver currently accepts only this specific recipe, machine, module, normal quality, item-only integer recipe, and a restricted product schema. It validates names, finite numeric values, module count and slots, and rejects the unsupported test cases. Its output is a **descriptor for research**, not permission to run a production transaction. Shared probability intervals other than the observed 0–1 are deliberately rejected rather than approximated. The scenario obtains data from the installed game prototypes; the pure resolver does not query the game itself, so a future boundary must authenticate the active mod version and build catalog descriptors from the correct force and configuration.

The catalog in this proof contains only selected prototype fields. It does not yet validate the complete native prototype or every planner field and cannot detect all scripted effects, recipe substitutions, technology restrictions, machine compatibility or all possible unsupported data. It copies the effect receiver as observed without implementing or validating all of its semantics. Other recipes, fluids and temperature, module eligibility, catalysts, quality transformations, spoilage, fuel, energy, dynamic Py effects, TURDs, persistence, multiplayer and native execution parity remain unverified. Inputs are not deducted and random results are not rolled. `ignored_by_productivity` is preserved, not yet applied. These omissions prohibit using the resolved descriptor as a playable factory.

## Reproduction

Run `python poc/recipe-resolver/run.py` on this machine with the exact installed mod archives listed in [versions.sha256](../poc/py/versions.sha256). The runner verifies archive hashes, creates a fresh unique isolated run, injects a fixture helper into a copied FP archive, and checks both process status and scenario markers. Logs and copied third-party archives stay under ignored `poc/recipe-resolver/runs/`; do not delete, move or overwrite them without the owner archive-and-verify rule. Inspect `HYPER_RECIPE_RESOLVER_RESULT` and `HYPER_RECIPE_RESOLVER_ASSERTIONS` in the run log.

Sources: [Factorio LuaRecipePrototype](https://lua-api.factorio.com/latest/classes/LuaRecipePrototype.html), [LuaEntityPrototype](https://lua-api.factorio.com/latest/classes/LuaEntityPrototype.html), [LuaItemPrototype](https://lua-api.factorio.com/latest/classes/LuaItemPrototype.html), [Factory Planner data interface](https://github.com/ClaudeMetz/FactoryPlanner/blob/master/data-interface.md), and the [Py numal recipes](https://github.com/pyanodon/pyalternativeenergy/blob/master/prototypes/recipes/numal/recipes-numal.lua). The measured installed runtime prototypes, not unpinned upstream branches, are the evidence for the values.
