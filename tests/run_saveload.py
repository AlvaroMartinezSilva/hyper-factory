"""Save and load test: an isolated headless server runs the `persist` scenario and saves mid-production,
then a new process loads that save with --test-save and verifies the factory carries on exactly.

Usage: python tests/run_saveload.py
`--test-scenario` cannot save (game.auto_save never writes there), hence the headless server.
Runs are kept under tests/runs/ (ignored by git). Nothing outside that folder is touched.
"""
from pathlib import Path
import json, os, shutil, subprocess, time, uuid

root = Path(__file__).resolve().parents[1]
exe = Path(os.environ.get("FACTORIO_EXE", r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe"))
data = exe.parents[2] / "data"
run = root / "tests" / "runs" / ("persist-" + uuid.uuid4().hex[:8])
mods = run / "mods"
mods.mkdir(parents=True)
version = json.loads((root / "mod/hyper-factory/info.json").read_text(encoding="utf-8"))["version"]
shutil.copytree(root / "mod/hyper-factory", mods / ("hyper-factory_" + version))
shutil.copytree(root / "tests/ingame/hyper-factory-tests", mods / "hyper-factory-tests_0.1.0")
entries = [{"name": "base", "enabled": True}, {"name": "space-age", "enabled": False}, {"name": "quality", "enabled": False},
           {"name": "elevated-rails", "enabled": False}, {"name": "hyper-factory", "enabled": True}, {"name": "hyper-factory-tests", "enabled": True}]
(mods / "mod-list.json").write_text(json.dumps({"mods": entries}), encoding="utf-8")


def config(stage):
    write = run / (stage + "-write")
    (write / "saves").mkdir(parents=True)
    cfg = run / (stage + "-config.ini")
    cfg.write_text("[path]\nread-data=" + data.as_posix() + "\nwrite-data=" + write.as_posix() + "\n", encoding="ascii")
    return write, cfg


def show(log):
    for line in log.splitlines():
        if "HYPER_TEST" in line or "Test passed" in line or "Saving finished" in line or "Error" in line or "ASSERT" in line:
            print(line)


print("Run directory:", run, flush=True)
settings = json.loads((data / "server-settings.example.json").read_text(encoding="utf-8"))
settings.update(name="HF test", require_user_verification=False, auto_pause=False)
settings["visibility"] = {"public": False, "lan": False}
(run / "server-settings.json").write_text(json.dumps(settings), encoding="utf-8")

write, cfg = config("server")
save = write / "saves" / "hyper-persist.zip"
logpath = write / "factorio-current.log"
server = subprocess.Popen([str(exe), "--server-settings", str(run / "server-settings.json"), "--config", str(cfg),
                           "--mod-directory", str(mods), "--start-server-load-scenario", "hyper-factory-tests/persist",
                           "--port", "0", "--disable-audio", "--no-log-rotation"])
done = False
deadline = time.monotonic() + 180
try:
    while time.monotonic() < deadline and server.poll() is None:
        if save.is_file() and logpath.exists() and "Saving finished" in logpath.read_text(encoding="utf-8", errors="replace"):
            done = True
            break
        time.sleep(1)
finally:
    if server.poll() is None:  # only the process this runner started
        server.terminate()
        server.wait(30)
log = logpath.read_text(encoding="utf-8", errors="replace") if logpath.exists() else ""
show(log)
if not done or "saving with acid crafts" not in log:
    raise SystemExit("server did not save: " + str(logpath))

write, cfg = config("verify")
proc = subprocess.run([str(exe), "--config", str(cfg), "--mod-directory", str(mods), "--test-save", str(save),
                       "--test-arg", "verify", "--test-ticks", "3000", "--disable-audio", "--no-log-rotation"], check=False)
logpath = write / "factorio-current.log"
log = logpath.read_text(encoding="utf-8", errors="replace") if logpath.exists() else ""
show(log)
if proc.returncode or "Test passed" not in log or "ASSERTIONS PASSED" not in log:
    raise SystemExit("FAILED; full log: " + str(logpath))
print("PASS")
