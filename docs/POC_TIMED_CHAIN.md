# Timed chain versus native machines

Executed 2026-11-30 with Factorio 2.1.25 build 88022, base only. Reproduce with `python poc/timed-chain/run.py normal` and `python poc/timed-chain/run.py blackout`.

## Setup

Two isolated electric networks, each fed by a 500 kJ scripted source. The native one powers two `assembling-machine-1` (iron gear wheel, then transport belt, with the gear hand-moved by script). The simulated one powers a single scripted sink drained by a [fixed-recipe model](../poc/timed-chain/mod/experiment.lua): 3 iron plates in escrow, 60 ticks "gear" plus 60 ticks "belt" phases at 4000/3 J per tick, and 250/3 J per tick idle drain. The model only advances a tick when the sink holds that tick's energy, and only releases 2 belts when the output chest accepts both.

## Measured results

| Run | Native finish tick | Model finish tick | Native energy | Model energy | Idle (60 ticks), both |
|---|---|---|---|---|---|
| Normal | 240 | 240 | 160,000 J | 160,000 J | 5,000 J |
| Blackout (poles removed ticks 150â€“210) | 300 | 299 | â‰ˆ161,422 J | 160,000 J | 5,000 J |

With continuous power the model matches the native chain exactly in timing and energy. During a blackout it diverges: native machines drain part of their internal buffer and keep a fraction of progress (0.500 â†’ 0.518) and pay about 1.4 kJ extra to refill on reconnection, while the model simply pauses on a whole tick. The model finished one tick early and used about 0.9% less energy.

## Conclusion

Per-tick, energy-gated simulation matches native behavior under full supply, but it is not exact under brownout or blackout. Either the engine has to model the native machine buffer (`energy_usage`, buffer size, drain) or the difference has to be documented as a bounded approximation and kept conservative, never in the player's favor. This is a 2-machine fixed recipe; it says nothing about performance, larger chains, modules or Py machines. Runs are kept under the ignored `poc/timed-chain/runs/`.
