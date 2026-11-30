# Pyanodons module and special-mechanic census

Executed 2026-11-30 with Factorio 2.1.25 build 88022 and the checksum-pinned Py set in [versions.sha256](../poc/py/versions.sha256), Space Age disabled. The goal is that **no Py recipe whose behavior depends on modules or other special mechanics is missed**. Instead of sampling fixtures, the census enumerates every final runtime prototype from the running game.

Reproduce: `python poc/py-module-census/run.py` dumps the prototypes to the run's `script-output/py-module-census.json`. Then run `python -I poc/py-module-census/analyze.py <dump> poc/py-module-census/results`. Outputs:
- [census-recipes.csv](../poc/py-module-census/results/census-recipes.csv): one row per flagged recipe, with its machines, the machines that need a module, recipe module categories and every eligible module.
- [census-summary.json](../poc/py-module-census/results/census-summary.json).

## Totals

- 12,802 recipes.
- 772 machine-like entities: crafting machines, drills, labs, beacons and anything with module slots.
- 327 module items in 57 module categories: 4 vanilla and 53 Py, mostly one per creature or plant family.

9,453 recipes carry at least one flag below; a recipe can carry several.

| Flag | Recipes | Meaning for Hyper Factory |
|---|---|---|
| `module-required` | 1,278 | Every visible machine for this recipe is effectively stopped without a module: `effect_receiver.base_effect.speed = -1`, with a speed floor of -0.9999, so the module is the *source* of speed, not a bonus. The compiler must require the exact module item, quantity and tier, and charge it as equipment. |
| `module-required-in-some-machines` | 29 | Only some machines need a module, mainly the `wpu-mk0x-turd` TURD variants. The required module depends on the TURD choice. |
| `recipe-module-categories` | 396 | The recipe itself whitelists module categories, for example `numal-mk02` accepts only `numal`. 255 of them are also `module-required`. |
| `machine-module-categories` | 2,054 | At least one machine accepts module categories other than the 4 vanilla ones (creature or plant modules). Eligibility is the intersection of the recipe's and the machine's categories, filtered by both `allowed_effects`. |
| `productivity-excluded-output` | 2,012 | Some product has `ignored_by_productivity`: the returned breeding animal, catalysts. 482 of these are module-required. Productivity must not multiply these amounts. |
| `probabilistic` | 3,485 | `independent_probability < 1`. 245 are also module-required. |
| `shared-probability` | 2 | Non-default `shared_probability` range, meaning correlated outputs: model the joint distribution or reject. |
| `ranged-amount` | 161 | Products with `amount_min`/`amount_max`. |
| `catalyst-or-cycle` | 746 | The same item or fluid is both ingredient and product, so the chain needs seeded internal buffers. |
| `fluid-temperature` | 233 | A product temperature or an ingredient temperature range. |
| `script-or-hidden-unlock` | 910 | No technology unlocks it and it is not enabled at start, so it is unlocked by script (TURD, caravans and similar). 404 of these are module-required. |
| `hidden` | 5,861 | Hidden prototypes: TURD variants, void and combustion helpers, and so on. Hidden is not unused, because TURD swaps machines onto hidden recipes. |
| `no-visible-machine` | 55 | Only hidden machines, or none, craft it, for example the `*-combustion` recipes used by scripted generators. Needs a dedicated adapter or rejection. |

## Additional runtime facts

- **Productivity is off for most Py recipes.** Recipe `allowed_effects`: 2,210 allow productivity and 10,592 forbid it; 902 also forbid quality. Generic "apply productivity" logic would overproduce.
- **Default `maximum_productivity` is 1,000,000** in this build, and no recipe differs.
- **No recipe raises `on_crafted_event`** (all 12,802). Crafting-triggered scripts are not used by this Py version; the dump keeps checking because later versions could add them.
- **No `trash` products** with Space Age disabled. Spoilage needs a separate census with Space Age enabled.
- **291 non-beacon machines** (185 assembling machines and 54 mining drills among them) **work only with a module.** Examples: `rc-mk01..04`, every `*-plantation`, `*-paddock`, `*-hive`, `*-pen` and `*-enclosure`, and drills such as `antimony-drill-mk0x` and `aluminium-mine`. The full list is under `special_machines` in the summary.
- **53 beacon prototypes**, including the Py Alternative Energy `beacon-AMx-FMy` grid, each with its own slots, effectivity and range. They are managed through the `py_beacons` remote interface.
- **Py remote interfaces present:** `caravans`, `py_beacons`, `py-drilling`, `on_nth_tick`, `pycoalprocessing`, `fp-integration-pyalienlife`, `fp-integration-pycoalprocessing` and `pywiki*`. Each one is scripted state invisible to recipe data, and each needs its own adapter or explicit rejection.
- **No inconsistency found:** every module-required recipe has at least one eligible module, usually 4 to 12. These are the mk01 to mk04 tiers of the creature, plus booster modules such as `sun-concentration-module`, `acidosis-module` and `dry-module`.

## Examples (from the CSV)

| Recipe | Machines | Recipe categories | Eligible modules |
|---|---|---|---|
| `numal-mk02` | rc-mk01..04, all module-required | numal | numal, numal-mk02..04 |
| `auog-pup-breeding-1` | rc-mk01..04 | auog | auog, auog-mk02..04, underground-chambers-module |
| `fawogae-1` | fawogae-plantation-mk01..04 | machine-restricted | fawogae, fawogae-mk02..04, acidosis-module-mk01..04, dry-module |
| `ralesia-1` | ralesia-plantation-mk01..04 | machine-restricted | ralesia, ralesia-mk02..04, sun-concentration-module-mk01..04 |

## Consequences for the compiler

1. **The CSV is the acceptance list.** A compressed factory that contains a flagged recipe is rejected until that flag has a passing native-versus-compressed fixture. Flags are cleared per mechanic, not per recipe name.
2. **The module provides the speed, not the machine.** With `base_effect.speed = -1`, effective speed comes entirely from module and beacon effects within the machine's `effect_receiver` limits. Compute this from the final prototypes, never from fixed tables.
3. **Modules are part of the build cost.** Creature modules are produced by other Py chains, sometimes by the same chain (breeding). Escrow holds them like machines, and an empty slot is never treated as filled.
4. **Apply productivity only where the recipe allows it,** and never to `ignored_by_productivity` amounts.
5. **Rerun and diff the census on every Py version, setting or DLC change,** so new or changed mechanics surface before they reach players.

## Limits

The heuristics are explicit in [analyze.py](../poc/py-module-census/analyze.py). "Needs module" uses only the machine's base speed effect and crafting speed; no recipe is executed. TURD changes recipes and machines at runtime ([POC_TURD.md](POC_TURD.md)), so this static snapshot covers every prototype but not which variant a save has selected. Settings-dependent prototypes, Space Age, quality and spoilage need further runs. Scripted entities (caravans, scripted drills, `on_nth_tick` handlers) are listed but not analyzed.

Two bugs were found and fixed while building the census, both caused by changes in Factorio 2.1. The recipe field `category` is now `categories` (a list), and product chance is `independent_probability` plus `shared_probability`, not `probability`. Any code written against older documentation will silently misclassify Py recipes.
