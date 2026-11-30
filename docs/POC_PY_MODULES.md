# Pyanodons module-dependent recipe experiment

Executed 2026-11-30 in Factorio 2.1.25 build 88022 with the locally installed Pyanodons modpack 3.1.0, Alien Life 3.1.9 and Alternative Energy 3.2.12 and the same dependency selection as the isolated [Py loading experiment](POC_PY.md). Space Age was disabled for this particular mod set. The test copied archives into a fresh isolated run; no existing mods, saves or user settings were modified. Each run retains a SHA-256 manifest under the ignored `poc/py-modules/runs/` directory.

## Setup

The [scenario](../poc/py-modules/mod/hf-py-modules-poc_0.0.1/scenarios/py-modules-3/control.lua) placed two actual Py `rc-mk01` reproductive complexes and enabled their real `numal-mk02` recipe. Both received the exact native recipe ingredients. One machine received a `numal` module; the other had no module. The scenario attempted to insert a vanilla `speed-module` into the machine with that recipe: `can_insert` returned false and `insert` returned zero. The `numal` module was accepted. This fixture intentionally refilled the machines' electrical buffers by script every tick, providing artificial power; it does not test energy conservation or supply behavior.

## Results

At tick 300 the machine without a module reported crafting speed approximately 0.00005 and progress 0.0000083333. With one numal it reported speed 0.5 and progress 0.0833333: a factor of 10,000 for this setup. At tick 3700 the numal machine had completed a cycle and its output contained 15 barrels and one cage; the probabilistic `numal-mk02` output happened to be zero in this single sample. Assertions passed and Factorio reported `Test passed at tick 3701`.

The upstream [reproductive complex definition](https://github.com/pyanodon/pyalienlife/blob/master/prototypes/buildings/reproductive-complex.lua) declares a strongly negative base speed effect; the upstream [numal item definition](https://github.com/pyanodon/pyalternativeenergy/blob/master/prototypes/items/items.lua) defines numal as a module. The recipe and machine behavior are version and settings dependent. This concrete case demonstrates why a compiler cannot assume modules are optional bonuses: omitting an allowed biological module almost stops this native recipe, and a generic module is not interchangeable.

## Reproduction and limits

Run `./poc/py-modules/run-v3.ps1 -FactorioExe "<absolute path to factorio.exe>"` from PowerShell. It requires the exact named locally installed mod archives and makes a separate unique run directory with a SHA-256 manifest. The test fixture directly enables a recipe and inserts ingredients, a module and artificial energy; it does not validate technology gates, construction cost, normal acquisition, native power consumption or emissions. It does not prove probability distributions, productivity, quality, spoilage, other recipes, TURD changes, save/load, multiplayer or Hyper Factory compatibility. One random result is not a statistical validation. First experiment failed due to a wrong inventory enum; retained logs and the corrected scenario are preserved, not silently deleted.
