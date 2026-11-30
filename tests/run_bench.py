"""Run the UPS benchmark cases one after another (never in parallel, so they do not compete for CPU).

Usage: python tests/run_bench.py [case ...]
Each case is a --test-arg for scenarios/bench: empty, native:N, hyper:N:F.
Prints the profiler's average wall time per tick over the measured window (whole game update).
"""
import re, subprocess, sys, time
from pathlib import Path

root = Path(__file__).resolve().parents[1]
cases = sys.argv[1:] or ["empty", "native:100", "native:1000", "native:10000",
                         "hyper:100:1", "hyper:1000:1", "hyper:10000:1", "hyper:100000:1",
                         "hyper:100000:100", "hyper:100000:1000"]
results = []
for case in cases:
    start = time.time()
    out = subprocess.run([sys.executable, str(root / "tests/run_ingame.py"), "bench", "1600", case],
                         capture_output=True, text=True, errors="replace", timeout=3600).stdout
    m = re.search(r"BENCH \S+ per-tick Duration: ([\d.]+)ms", out)
    built = re.search(r"entities=(\d+)", out)
    gears = re.search(r"gears_made=(\d+)", out)
    ms = float(m.group(1)) if m else None
    results.append((case, built.group(1) if built else "?", ms))
    print(f"{case:22s} entities={results[-1][1]:>8s} per_tick_ms={ms} gears={gears.group(1) if gears else '?'}"
          f" wall_s={time.time() - start:.0f}"
          + ("" if m else "  FAILED:\n" + out[-1500:]), flush=True)
