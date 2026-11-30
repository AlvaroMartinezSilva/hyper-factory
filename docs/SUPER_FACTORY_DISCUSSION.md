# Draft post for the Super Factory discussion page

Target: https://mods.factorio.com/mod/super-factory/discussion (new thread). Posting needs the owner's Factorio account, so this is a ready-to-paste draft.

**Title:** Working on Pyanodons support (module-dependent recipes, partial multi-step chains) – where is the source repo?

**Body:**

Hi! Thanks for Super Factory, it's the closest thing to what I want for my Pyanodons runs.

I'm working on improvements aimed at Pyanodons, and I'd like to contribute them back to Super Factory as a merge request instead of splitting the community. Could you share the source repository (GitHub/GitLab/anything), or tell me how you prefer to receive contributions?

What I have so far, MIT-licensed like Super Factory: https://github.com/AlvaroMartinezSilva/hyper-factory

- A runtime census of all 12,802 Py recipes. 1,278 of them only run with a creature module (the machine has base speed -1, so the module is the whole speed), 2,054 use Py-only module categories, 2,012 exclude part of the output from productivity, and only 2,210 recipes allow productivity at all. The list is in `docs/PY_MODULE_CENSUS.md`.
- Speed, productivity and consumption are read from the live machines (so modules and beacons, including TURD hidden beacons, are exact). A module-less Py farm is rejected with a clear message instead of being compressed at 0.01% speed.
- A step-based simulation: when only part of a chain has inputs, those steps still run and keep their intermediates buffered; independent lines advance in parallel; buffers are bounded with back-pressure; only whole crafts; energy shortage slows everything like a real brownout. It has unit tests for conservation and determinism and in-game tests against an identical native chain.
- Machines, beacons and modules are kept in escrow and returned on unpack.

Things Super Factory currently excludes that I'd like to work on next: spoilage, fluids with temperature, probabilistic outputs (already handled as exact expected value with deterministic carry), and Py beacons.

Happy to adapt to your code structure. Thanks!
