# Hyper Factory

Independent research and development project for a Factorio mod that compresses production chains into simulated factories, with Pyanodons as a primary target. **Research and feasibility stage: this is not yet a playable mod.**

Start with [research](docs/RESEARCH.md), [architecture](docs/ARCHITECTURE.md), [compatibility matrix](docs/PYANODONS_COMPATIBILITY.md), [decisions](docs/DECISIONS.md), and [progress and handoff](docs/PROGRESS.md). Research source checkouts are in `research/sources/` locally and deliberately excluded from Git; see the manifest for revisions and upstream terms. No upstream code has been incorporated.

Target is Factorio 2.1, subject to pinning a specific game, DLC, and mod set for validation. No UPS improvement or gameplay compatibility has been measured. The critical in-game experiments must pass before committing to full implementation.

## Executed experiments

Factorio 2.1.25 is installed on the development machine. Isolated scenarios exercise a small standalone graph engine, energy interfaces, fluid operations, a native lab, planner interface availability, Pyanodons prototype loading, blueprint tags and a proposed spoilage freeze policy. See [progress](docs/PROGRESS.md) and each linked experiment for actual results and limitations. The user requested that items stop aging while inside the machine; this differs intentionally from normal game behavior. These experiments do not constitute a playable mod.

For the basic entity and spoilage scenarios, run `./poc/entity/run.ps1 -FactorioExe "<path to factorio.exe>"` and `./poc/spoilage/run.ps1 -FactorioExe "<path to factorio.exe>"`. Each run preserves its own isolated artifacts.

## License

MIT, see [LICENSE](LICENSE). Third-party mods referenced in research (Pyanodons, Factory Planner, Super Factory and others) keep their own licenses and are not included in this repository.
