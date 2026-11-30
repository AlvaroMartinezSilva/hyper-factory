"""Dump final runtime prototypes for the checksum-pinned Py set in a fresh isolated run."""
from pathlib import Path
import hashlib, json, os, shutil, subprocess, uuid
root=Path(__file__).resolve().parent
exe=Path(r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe")
installed=Path(os.environ["APPDATA"])/"Factorio/mods"
run=root/"runs"/uuid.uuid4().hex; mods=run/"mods"; mods.mkdir(parents=True)
entries=[{"name":"base","enabled":True},{"name":"space-age","enabled":False}]
for line in (root.parent/"py/versions.sha256").read_text().splitlines():
    checksum,name=line.split(None,1); name=name.strip(); source=installed/name
    with source.open("rb") as f: actual=hashlib.file_digest(f,"sha256").hexdigest()
    if actual!=checksum: raise ValueError("unexpected archive hash: "+name)
    shutil.copyfile(source,mods/name); entries.append({"name":name.rsplit("_",1)[0],"enabled":True})
shutil.copytree(root/"mod",mods/"hyper-py-module-census_0.0.1")
entries.append({"name":"hyper-py-module-census","enabled":True})
(mods/"mod-list.json").write_text(json.dumps({"mods":entries}))
out=run/"write-data"; out.mkdir(); config=run/"config.ini"
config.write_text("[path]\nread-data=C:/Program Files (x86)/Steam/steamapps/common/Factorio/data\nwrite-data="+out.as_posix()+"\n")
print("Run directory:",run,flush=True)
result=subprocess.run([str(exe),"--config",str(config),"--mod-directory",str(mods),"--test-scenario","hyper-py-module-census/dump","--test-ticks","50"],check=False)
logpath=out/"factorio-current.log"; log=logpath.read_text(encoding="utf-8",errors="replace") if logpath.exists() else ""
for l in log.splitlines():
    if "HYPER_CENSUS" in l or "Test passed" in l or "Error" in l: print(l)
dump=out/"script-output"/"py-module-census.json"
if result.returncode or "HYPER_CENSUS_DONE" not in log or not dump.is_file(): raise SystemExit("Census failed; inspect "+str(logpath))
print("Dump:",dump)
