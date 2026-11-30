# Sequential native chain: energy and timing

Executed 2026-11-30 with Factorio 2.1.25 build 88022, Space Age disabled, isolated mod and write-data directories. The scenario constructs two real vanilla assembling-machine-1 entities, one for iron gears and one for transport belts, connected to a pole and an electric-energy-interface source. Script precharges the source with 500 kJ: this is a measured budget, not modeled generation or fuel. The user save, installed mod set and configuration are not touched.

## Method

Machines have their native recipes and no modules. After a 60-tick idle measurement, at tick 120 the script inserts two plates into the gear machine and one plate into the belt machine. Only after a real gear is produced does it insert the gear into the belt machine and remove it from the first output, within the same synchronous test callback. This is a script-mediated transfer, **not** an inserter, and its temporary insert-before-remove technique is not a general production transfer protocol. Completion requires the first output and both machine input inventories to be empty and the belt output to contain two belts.

At each observation, the accounted energy is `source.energy + gear.energy + belt.energy`; this avoids counting energy merely moved into machine buffers as consumed. Idle energy is the total at tick 60 minus tick 120. Production energy is the total immediately after ingredients are supplied at tick 120 minus the total when two belts first appear. The setup has no other electrical devices or modeled losses. Energy is measured through those three buffers, not a proof of all possible game/network effects.

## Results

| Condition | Gear transferred | Belts complete | Ticks from ingredients | Production interval energy | Two-machine idle, 60 ticks |
|---|---:|---:|---:|---:|---:|
| Continuous power | 180 | 240 | 120 | 160,000 J | 5,000 J |
| Pole removed after tick 150 and replaced at tick 210 | 240 | 300 | 180 | 161,422.22 J | 5,000 J |

Both scenarios assert the recorded time and energy within one joule and logged assertions passed. At disconnection the machines' combined buffers still contained energy; at reconnection both had reached zero. The blackout case therefore includes partial buffered operation and an extra 60 ticks of elapsed time; its measured expenditure differs from the continuous run. The idle reading is for this exact two-machine, configured-recipe, no-ingredients setup; it is not a universal idle formula.

The earlier [vertical accounting demo](POC_VERTICAL_SLICE.md) debits 200,000 J instantly. In these two cases that exceeds the observed production-interval figures, but the scenarios still differ materially in duration, idle consumption, outages, intermediate buffering and scheduling. The fixed debit does not reproduce this temporal behavior and is not established as an upper bound or equivalence for any other setup. These experiments do not establish conservation over arbitrary factory lifetimes, actual fuel generation, disabled machines, different prototypes, modules, productivity, quality, pollution, fluid/heat energy, Pyanodons, multiplayer or UPS.

## Reproduction

Run `python poc/energy-chain/run.py normal` and `python poc/energy-chain/run.py blackout` on this machine. Each run creates a fresh GUID-named ignored directory; `run.py` checks exit code, `Test passed` and `HYPER_CHAIN_ASSERTIONS_PASSED`. Successful raw logs are preserved under `poc/energy-chain/runs/a03a4deb958546019a535a74c9d0cd2b/` and `poc/energy-chain/runs/862c50047c374ef1952c0f5e50250513/` respectively. Existing ignored data must not be deleted or overwritten without the owner's archive-and-verify rule.
