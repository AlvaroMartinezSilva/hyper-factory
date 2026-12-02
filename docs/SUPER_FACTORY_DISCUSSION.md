# Draft post for the Super Factory discussion page

Target: https://mods.factorio.com/mod/super-factory/discussion (new thread). Posting needs the owner's Factorio account, so this is a ready-to-paste draft.

**Title:** Hyper Factory: a Pyanodons-ready take on Super Factory (library of plans, Factory Planner import, power, research) – where is the source repo?

**Body:**

Hi! Thanks for Super Factory, it's the closest thing to what I want for my Pyanodons runs.

I've been building on the same idea and it has grown into its own mod, Hyper Factory (MIT, like Super Factory): https://github.com/AlvaroMartinezSilva/hyper-factory

I'd still much rather merge the useful parts back into Super Factory than split the community. Could you share the source repository (GitHub/GitLab/anything), or tell me how you prefer to receive contributions?

What it does today:

- **Pyanodons.** A runtime census of all 12,802 Py recipes (`docs/PY_MODULE_CENSUS.md`): 1,278 only run with a creature module, 2,054 use Py-only module categories, 2,012 exclude part of the output from productivity. Speed, productivity and consumption are read from the live machines, so modules, beacons and TURD hidden beacons are exact; a module-less Py farm is rejected with a clear message instead of being compressed at 0.01% speed.
- **Step-based simulation.** When only part of a chain has inputs, those steps still run and keep their intermediates buffered; independent lines advance in parallel; buffers are bounded with back-pressure; only whole crafts; an energy shortage slows everything like a real brownout. Fluids (with temperature), spoilage, quality and probabilistic outputs (exact expected value with a deterministic carry) are modelled. Unit tests cover conservation and determinism; in-game tests compare against an identical native chain (39 scenarios).
- **Plans and library.** A building runs a plan from a shared library (versions, bind/unbind). Plans come from built machines, from a form (machines, mining drills, offshore pumps, labs) or from a Factory Planner factory (import).
- **Factory Planner import.** Recipes, mining, offshore pumps, boilers/generators (as power equipment) and research lines (as labs that really research the current technology) are imported with their modules and beacons; what is not supported yet (agricultural towers, rocket launches) is reported, never guessed.
- **Power.** Solar, wind, accumulators, boilers and turbines inside a building, with optional export to the grid.
- **Partial operation and shared machines.** A building short of machines runs every line at the share it has, and lines of identical machines lend each other machines when one of them is held back (a furnace alternates between the bricks and plates that need it).
- **Logistics.** Item ports work with inserters, loaders (vanilla and mods), logistic robots (requester chest slots) and circuit wires.
- Machines, beacons and modules are kept in escrow and returned on unpack.

Things I'd like to work on next: agricultural towers and rocket launches in the importer, beacons on research lines, and Py beacons.

Happy to adapt to your code structure. Thanks!
