"""Take real in-game screenshots of the factory with a graphical Factorio window (not part of the suite).

Usage: python tests/run_screenshot.py
Loads scenarios/guishot as a normal game in an isolated directory under tests/runs/ and waits for the PNGs it writes
(hf_gui.png: the building window with its plan picker; hf_world.png: the building and its ports; hf_library.png: the
overview's plan library), then closes the game.
Factorio on Steam relaunches itself through Steam unless a steam_appid.txt sits next to the working directory, so
this copies only factorio.exe and steam_api64.dll into the run directory (the installation is not touched).
"""
from pathlib import Path
import json, os, shutil, subprocess, time, uuid

root = Path(__file__).resolve().parents[1]
exe = Path(os.environ.get("FACTORIO_EXE", r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe"))
run = root / "tests" / "runs" / ("shot-" + uuid.uuid4().hex[:8])
mods = run / "mods"
mods.mkdir(parents=True)
version = json.loads((root / "mod/hyper-factory/info.json").read_text(encoding="utf-8"))["version"]
shutil.copytree(root / "mod/hyper-factory", mods / ("hyper-factory_" + version))
shutil.copytree(root / "tests/ingame/hyper-factory-tests", mods / "hyper-factory-tests_0.1.0")
entries = [{"name": n, "enabled": n in ("base", "hyper-factory", "hyper-factory-tests")}
           for n in ("base", "space-age", "quality", "elevated-rails", "hyper-factory", "hyper-factory-tests")]
(mods / "mod-list.json").write_text(json.dumps({"mods": entries}), encoding="utf-8")
write = run / "write-data"
write.mkdir()
(run / "config.ini").write_text("[path]\nread-data=" + (exe.parents[2] / "data").as_posix() + "\nwrite-data=" + write.as_posix() + "\n", encoding="ascii")
(run / "bin").mkdir()
shutil.copy(exe, run / "bin")
shutil.copy(exe.parent / "steam_api64.dll", run / "bin")
(run / "steam_appid.txt").write_text("427520")
proc = subprocess.Popen([str(run / "bin" / "factorio.exe"), "--config", str(run / "config.ini"), "--mod-directory", str(mods),
                         "--load-scenario", "hyper-factory-tests/guishot", "--window-size", "1600x900", "--disable-audio",
                         "--no-log-rotation"], cwd=run)
out = write / "script-output"
last = out / "hf_library.png"  # the scenario writes it last, after hf_gui.png and hf_world.png
for _ in range(150):
    time.sleep(2)
    if last.exists() and last.stat().st_size > 0:
        time.sleep(3)
        break
    if proc.poll() is not None:
        break
proc.kill()
print("run:", run)
for f in sorted(out.glob("*.png")) if out.exists() else []:
    print("screenshot:", f)
