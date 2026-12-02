"""Run the whole test suite, several Factorio instances at once.

Usage: python tests/run_all.py [--jobs N] [--py-jobs M] [--only name,name] [--skip-py]
Each in-game run already uses its own fresh directory under tests/runs/, so runs never share files.
Pyanodons runs need several GB of memory each, so they have their own, smaller limit (default 2).
"""
from pathlib import Path
import argparse, subprocess, sys, threading, time
from concurrent.futures import ThreadPoolExecutor

root = Path(__file__).resolve().parents[1]
py = sys.executable

# name: (command, uses Pyanodons)
SUITE = {
    "unit": ([str(root / "tools/.venv/Scripts/python.exe"), "tests/run_lua_tests.py"], False),
    "vanilla": ([py, "tests/run_ingame.py", "vanilla"], False),
    "fluids": ([py, "tests/run_ingame.py", "fluids", "4400"], False),
    "burner": ([py, "tests/run_ingame.py", "burner", "4400"], False),
    "blueprint": ([py, "tests/run_ingame.py", "blueprint", "4400"], False),
    "power": ([py, "tests/run_ingame.py", "power", "3000"], False),
    "solar": ([py, "tests/run_ingame.py", "solar", "6000"], False),
    "fixedgen": ([py, "tests/run_ingame.py", "fixedgen", "900"], False),
    "fpmining": ([py, "tests/run_ingame.py", "fpmining", "3000"], False),
    "addpower": ([py, "tests/run_ingame.py", "addpower", "3000"], False),
    "pypower": ([py, "tests/run_ingame.py", "pypower", "3000"], True),
    "gui": ([py, "tests/run_ingame.py", "gui", "300"], False),
    "lines": ([py, "tests/run_ingame.py", "lines", "300"], False),
    "pumps": ([py, "tests/run_ingame.py", "pumps", "300"], False),
    "loaders": ([py, "tests/run_ingame.py", "loaders", "300"], False),
    "partial": ([py, "tests/run_ingame.py", "partial", "3100"], False),
    "labs": ([py, "tests/run_ingame.py", "labs", "1800"], False),
    "mining": ([py, "tests/run_ingame.py", "mining", "3800"], False),
    "poweronly": ([py, "tests/run_ingame.py", "poweronly", "1000"], False),
    "buffer": ([py, "tests/run_ingame.py", "buffer", "3400"], False),
    "accumulators": ([py, "tests/run_ingame.py", "accumulators", "1600"], False),
    "requests": ([py, "tests/run_ingame.py", "requests", "400"], False),
    "autopower": ([py, "tests/run_ingame.py", "autopower", "500"], False),
    "burnloop": ([py, "tests/run_ingame.py", "burnloop", "24500"], False),
    "fpvanilla": ([py, "tests/run_ingame.py", "fpvanilla", "3000"], False),
    "multiplier": ([py, "tests/run_ingame.py", "multiplier", "3000"], False),
    "saspoil": ([py, "tests/run_ingame.py", "saspoil", "2000"], False),
    "saquality": ([py, "tests/run_ingame.py", "saquality", "37000"], False),
    "saveload": ([py, "tests/run_saveload.py"], False),
    "pyfluidfuel": ([py, "tests/run_ingame.py", "pyfluidfuel"], True),
    "pyheat": ([py, "tests/run_ingame.py", "pyheat", "20000"], True),
    "pyfp": ([py, "tests/run_ingame.py", "pyfp", "1000"], True),
    "pycompile": ([py, "tests/run_ingame.py", "pycompile", "600"], True),
    "export": ([py, "tests/run_ingame.py", "export", "2800"], False),
    "robots":([py, "tests/run_ingame.py", "robots", "3700"], False),
    "research":([py, "tests/run_ingame.py", "research", "1600"], False),
    "pyexport": ([py, "tests/run_ingame.py", "pyexport", "1600"], True),
    "pyresearch":([py, "tests/run_ingame.py", "pyresearch", "600"], True),
    "py": ([py, "tests/run_ingame.py", "py", "400000"], True),
}

ap = argparse.ArgumentParser()
ap.add_argument("--jobs", type=int, default=4)
ap.add_argument("--py-jobs", type=int, default=2)
ap.add_argument("--only", default="")
ap.add_argument("--skip-py", action="store_true")
args = ap.parse_args()
names = [n for n in SUITE if (not args.only or n in args.only.split(",")) and not (args.skip_py and SUITE[n][1])]
py_slots = threading.Semaphore(args.py_jobs)
logs = root / "tests" / "runs" / "suite"
logs.mkdir(parents=True, exist_ok=True)


def run(name):
    cmd, uses_py = SUITE[name]
    start = time.time()
    if uses_py:
        py_slots.acquire()
    try:
        out = logs / (name + ".txt")
        with out.open("w", encoding="utf-8") as f:
            code = subprocess.run(cmd, cwd=root, stdout=f, stderr=subprocess.STDOUT).returncode
        text = out.read_text(encoding="utf-8", errors="replace")
        ok = code == 0 and ("PASS" in text or "passed" in text.lower())
        print(f"{'PASS' if ok else 'FAIL'} {name} ({time.time() - start:.0f} s){'' if ok else ' -> ' + str(out)}", flush=True)
        return name, ok
    finally:
        if uses_py:
            py_slots.release()


# Py runs first: they are the longest.
names.sort(key=lambda n: not SUITE[n][1])
with ThreadPoolExecutor(max_workers=args.jobs) as pool:
    results = list(pool.map(run, names))
failed = [n for n, ok in results if not ok]
print(f"{len(results) - len(failed)}/{len(results)} passed" + (": failed " + ", ".join(failed) if failed else ""))
sys.exit(1 if failed else 0)
