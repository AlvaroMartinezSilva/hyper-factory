"""Run pure-Lua unit tests outside Factorio using lupa (Lua 5.4 runtime).

Setup once: python -m venv tools/.venv && tools/.venv/Scripts/python -m pip install lupa
Run:        tools/.venv/Scripts/python tests/run_lua_tests.py
Factorio uses Lua 5.2; the engine avoids 5.3+ features, and the in-game scenario reruns these checks.
"""
from pathlib import Path
import sys
from lupa import lua54

root = Path(__file__).resolve().parents[1]
lua = lua54.LuaRuntime(unpack_returned_tuples=True)
engine = lua.execute((root / "mod/hyper-factory/scripts/engine.lua").read_text(encoding="utf-8"))
lua.globals().ENGINE = engine
lua.globals().SOLAR = lua.execute((root / "mod/hyper-factory/scripts/solar.lua").read_text(encoding="utf-8"))
failed = 0
for spec in sorted((root / "tests").glob("*_spec.lua")):
    print("==", spec.name)
    failed += int(lua.execute(spec.read_text(encoding="utf-8")) or 0)
sys.exit(1 if failed else 0)
