"""Run the planner export PoC in a new isolated directory; preserve all runs."""
from pathlib import Path
import os, shutil, subprocess, sys, uuid, zipfile
root = Path(__file__).resolve().parent
exe = Path(r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe")
run = root / "runs" / uuid.uuid4().hex
mods = run / "mods"
mods.mkdir(parents=True)
shutil.copytree(root / "mod", mods / "hyper-vertical-poc_0.0.1")
(mods / "mod-list.json").write_text('{"mods":[{"name":"base","enabled":true},{"name":"space-age","enabled":false},{"name":"hyper-vertical-poc","enabled":true}]}')
write_data = run / "write-data"
write_data.mkdir()
config = run / "config.ini"
config.write_text("[path]\nread-data=C:/Program Files (x86)/Steam/steamapps/common/Factorio/data\nwrite-data=" + write_data.as_posix() + "\n")
scenario = sys.argv[1] if len(sys.argv) > 1 else "probe"
markers = {"probe": "HYPER_VERTICAL assertions passed", "baseline": "HYPER_NATIVE_BASELINE assertions passed"}
if scenario not in markers:
    raise SystemExit("Unknown scenario")
result = subprocess.run([str(exe), "--config", str(config), "--mod-directory", str(mods), "--test-scenario", "hyper-vertical-poc/" + scenario, "--test-ticks", "300"], check=False)
print("Run directory:", run, flush=True)
log_path = write_data / "factorio-current.log"
log = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
if result.returncode or "Test passed" not in log or markers[scenario] not in log:
    raise SystemExit("Factorio test did not complete successfully; inspect " + str(log_path))
raise SystemExit(0)
