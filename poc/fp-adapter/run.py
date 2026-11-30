"""Run the planner export PoC in a new isolated directory; preserve all runs."""
from pathlib import Path
import os, shutil, subprocess, sys, uuid, zipfile
root = Path(__file__).resolve().parent
exe = Path(r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe")
archive = Path(os.environ["APPDATA"]) / "Factorio/mods/factoryplanner_2.1.22.zip"
run = root / "runs" / uuid.uuid4().hex
mods = run / "mods"
dest = mods / "factoryplanner_2.1.22"
dest.mkdir(parents=True)
with zipfile.ZipFile(archive) as source:
    for entry in source.infolist():
        parts = Path(entry.filename).parts
        if len(parts) < 2 or entry.is_dir():
            continue
        target = dest.joinpath(*parts[1:]).resolve()
        if not target.is_relative_to(dest.resolve()):
            raise ValueError("unsafe archive member: " + entry.filename)
        target.parent.mkdir(parents=True, exist_ok=True)
        data = source.read(entry)
        if target == dest / "control.lua":
            data += b"\nrequire(\"hyper_fixture_helper\")\n"
        target.write_bytes(data)
shutil.copyfile(root / "helper_modules.lua", dest / "hyper_fixture_helper.lua")
shutil.copytree(root / "mod", mods / "hyper-fp-adapter-poc_0.0.1")
write_data = run / "write-data"
write_data.mkdir()
config = run / "config.ini"
config.write_text("[path]\nread-data=C:/Program Files (x86)/Steam/steamapps/common/Factorio/data\nwrite-data=" + write_data.as_posix() + "\n")
scenario = sys.argv[1] if len(sys.argv) > 1 else "probe"
markers = {"assertions": "HYPER_FP_REAL_ASSERTIONS passed", "modules": "HYPER_FP_MODULES", "probe": "HYPER_FP_ADAPTER real export and rejection assertions passed"}
if scenario not in markers:
    raise SystemExit("Unknown scenario")
result = subprocess.run([str(exe), "--config", str(config), "--mod-directory", str(mods), "--test-scenario", "hyper-fp-adapter-poc/" + scenario, "--test-ticks", "60"], check=False)
print("Run directory:", run, flush=True)
log_path = write_data / "factorio-current.log"
log = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
if result.returncode or "Test passed" not in log or markers[scenario] not in log:
    raise SystemExit("Factorio test did not complete successfully; inspect " + str(log_path))
raise SystemExit(0)
