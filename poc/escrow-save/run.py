"""Prove escrow save/reload: an isolated headless server saves, then a new --test-save process verifies."""
from pathlib import Path
import json, shutil, subprocess, time, uuid
root=Path(__file__).resolve().parent
exe=Path(r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe")
data=exe.parents[2]/"data"
run=root/"runs"/uuid.uuid4().hex; mods=run/"mods"; mods.mkdir(parents=True)
shutil.copytree(root/"mod",mods/"hyper-escrow-save-poc_0.0.1")
(mods/"mod-list.json").write_text('{"mods":[{"name":"base","enabled":true},{"name":"space-age","enabled":false},{"name":"hyper-escrow-save-poc","enabled":true}]}',encoding="utf-8")
def config(stage):
    write=run/(stage+"-runtime"); (write/"saves").mkdir(parents=True); cfg=run/(stage+"-config.ini")
    cfg.write_text("[path]\nread-data="+data.as_posix()+"\nwrite-data="+write.as_posix()+"\n",encoding="ascii")
    return write,cfg
def show(log):
    for line in log.splitlines():
        if "HYPER_ESCROW_SAVE" in line or "Test passed" in line or "Saving finished" in line or "Error" in line: print(line)
print("Run directory:",run,flush=True)
settings=json.loads((data/"server-settings.example.json").read_text(encoding="utf-8"))
settings.update(name="HF PoC",require_user_verification=False,auto_pause=False); settings["visibility"]={"public":False,"lan":False}
(run/"server-settings.json").write_text(json.dumps(settings),encoding="utf-8")
write,cfg=config("setup")
save=write/"saves"/"hyper-escrow-save.zip"; logpath=write/"factorio-current.log"
server=subprocess.Popen([str(exe),"--server-settings",str(run/"server-settings.json"),"--config",str(cfg),"--mod-directory",str(mods),
    "--start-server-load-scenario","hyper-escrow-save-poc/persist","--port","0","--disable-audio","--no-log-rotation"])
done=False; deadline=time.monotonic()+90
try:
    while time.monotonic()<deadline and server.poll() is None:
        if save.is_file() and logpath.exists() and "Saving finished" in logpath.read_text(encoding="utf-8",errors="replace"): done=True; break
        time.sleep(1)
finally:
    if server.poll() is None: server.terminate(); server.wait(30)   # only the process this runner started
log=logpath.read_text(encoding="utf-8",errors="replace") if logpath.exists() else ""; show(log)
if not done or "HYPER_ESCROW_SAVE setup" not in log: raise SystemExit("Server did not complete the isolated save: "+str(logpath))
write,cfg=config("verify")
proc=subprocess.run([str(exe),"--config",str(cfg),"--mod-directory",str(mods),"--test-save",str(save),"--test-arg","verify","--disable-audio","--no-log-rotation"],check=False)
logpath=write/"factorio-current.log"; log=logpath.read_text(encoding="utf-8",errors="replace") if logpath.exists() else ""; show(log)
if proc.returncode or "Test passed" not in log or "HYPER_ESCROW_SAVE assertions passed" not in log: raise SystemExit("Verify failed: "+str(logpath))
print("PASS")
