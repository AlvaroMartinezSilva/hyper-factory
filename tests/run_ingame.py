"""Run an in-game test scenario in a fresh, isolated Factorio directory.

Usage: python tests/run_ingame.py vanilla            (base game only)
       python tests/run_ingame.py py                 (checksum-pinned Pyanodons set, see poc/py/versions.sha256)
       Scenarios starting with "sa" enable Space Age, "py" Pyanodons; containing "fp" add Factory Planner.
Runs are kept under tests/runs/ (ignored by git). Nothing outside that folder is touched.
"""
from pathlib import Path
import hashlib, json, os, shutil, subprocess, sys, uuid

root = Path(__file__).resolve().parents[1]
exe = Path(os.environ.get("FACTORIO_EXE", r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe"))
scenario = sys.argv[1] if len(sys.argv) > 1 else "vanilla"
ticks = sys.argv[2] if len(sys.argv) > 2 else "3000"
run = root / "tests" / "runs" / (scenario + "-" + uuid.uuid4().hex[:8])
mods = run / "mods"
mods.mkdir(parents=True)
space_age = scenario.startswith("sa")  # sa* scenarios need Space Age (spoilage, biochamber)
entries = [{"name": "base", "enabled": True}, {"name": "space-age", "enabled": space_age},
           {"name": "quality", "enabled": space_age}, {"name": "elevated-rails", "enabled": space_age}]
if scenario.startswith("py"):
    installed = Path(os.environ["APPDATA"]) / "Factorio/mods"
    for line in (root / "poc/py/versions.sha256").read_text().splitlines():
        checksum, name = line.split(None, 1)
        name = name.strip()
        source = installed / name
        with source.open("rb") as f:
            if hashlib.file_digest(f, "sha256").hexdigest() != checksum:
                raise SystemExit("unexpected archive hash: " + name)
        shutil.copyfile(source, mods / name)
        entries.append({"name": name.rsplit("_", 1)[0], "enabled": True})
if "fp" in scenario:
    # Factory Planner (pinned), with a test helper appended to its control.lua so scenarios can build plans.
    import zipfile
    archive = Path(os.environ["APPDATA"]) / "Factorio/mods/factoryplanner_2.1.22.zip"
    with archive.open("rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != "007c343fa1ed0d32d58863774d05f64773fb8b05bc1a5eeb365af93a96d0a4c2":
            raise SystemExit("unexpected Factory Planner archive hash")
    dest = mods / "factoryplanner_2.1.22"
    dest.mkdir()
    with zipfile.ZipFile(archive) as z:
        for entry in z.infolist():
            parts = Path(entry.filename).parts
            if len(parts) < 2 or entry.is_dir():
                continue
            target = dest.joinpath(*parts[1:]).resolve()
            if not target.is_relative_to(dest.resolve()):
                raise SystemExit("unsafe archive path")
            target.parent.mkdir(parents=True, exist_ok=True)
            data = z.read(entry)
            if target == (dest / "control.lua").resolve():
                data += b'\nrequire("hyper_fp_helper")\n'
            target.write_bytes(data)
    shutil.copyfile(root / "tests/ingame/fp_helper.lua", dest / "hyper_fp_helper.lua")
    entries.append({"name": "factoryplanner", "enabled": True})
version = json.loads((root / "mod/hyper-factory/info.json").read_text(encoding="utf-8"))["version"]
shutil.copytree(root / "mod/hyper-factory", mods / ("hyper-factory_" + version))
shutil.copytree(root / "tests/ingame/hyper-factory-tests", mods / "hyper-factory-tests_0.1.0")
entries += [{"name": "hyper-factory", "enabled": True}, {"name": "hyper-factory-tests", "enabled": True}]
(mods / "mod-list.json").write_text(json.dumps({"mods": entries}), encoding="utf-8")
write = run / "write-data"
write.mkdir()
config = run / "config.ini"
data_dir = exe.parents[2] / "data"
config.write_text("[path]\nread-data=" + data_dir.as_posix() + "\nwrite-data=" + write.as_posix() + "\n", encoding="ascii")
print("Run directory:", run, flush=True)
proc = subprocess.run([str(exe), "--config", str(config), "--mod-directory", str(mods),
                       "--test-scenario", "hyper-factory-tests/" + scenario, "--test-ticks", ticks,
                       "--disable-audio", "--no-log-rotation"]
                      + (["--test-arg", sys.argv[3]] if len(sys.argv) > 3 else []), check=False)
logpath = write / "factorio-current.log"
log = logpath.read_text(encoding="utf-8", errors="replace") if logpath.exists() else ""
for line in log.splitlines():
    if "HYPER_TEST" in line or "Test passed" in line or "Test failed" in line or "Error" in line or "ASSERT" in line:
        print(line)
if proc.returncode or "Test passed" not in log or "ASSERTIONS PASSED" not in log:
    raise SystemExit("FAILED; full log: " + str(logpath))
print("PASS")
