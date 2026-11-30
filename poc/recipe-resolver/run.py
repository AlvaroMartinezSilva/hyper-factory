"""Run pinned Py and Factory Planner fixture in a fresh directory."""
from pathlib import Path
import hashlib, json, os, shutil, subprocess, uuid, zipfile
root=Path(__file__).resolve().parent
exe=Path(r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe")
installed=Path(os.environ["APPDATA"])/"Factorio/mods"
run=root/"runs"/uuid.uuid4().hex; mods=run/"mods"; mods.mkdir(parents=True)
entries=[{"name":"base","enabled":True},{"name":"space-age","enabled":False}]
for line in (root.parent/"py/versions.sha256").read_text().splitlines():
    checksum, name=line.split(None,1); name=name.strip(); source=installed/name
    with source.open("rb") as f: actual=hashlib.file_digest(f,"sha256").hexdigest()
    if actual!=checksum: raise ValueError("unexpected archive hash: "+name)
    shutil.copyfile(source,mods/name)
    entries.append({"name":name.rsplit("_",1)[0],"enabled":True})
archive=installed/"factoryplanner_2.1.22.zip"
with archive.open("rb") as f: digest=hashlib.file_digest(f,"sha256").hexdigest()
if digest!="007c343fa1ed0d32d58863774d05f64773fb8b05bc1a5eeb365af93a96d0a4c2": raise ValueError("Unexpected Factory Planner archive hash")
dest=mods/"factoryplanner_2.1.22";dest.mkdir()
with zipfile.ZipFile(archive) as source:
    for entry in source.infolist():
        parts=Path(entry.filename).parts
        if len(parts)<2 or entry.is_dir(): continue
        target=dest.joinpath(*parts[1:]).resolve()
        if not target.is_relative_to(dest.resolve()): raise ValueError("Unsafe archive path")
        target.parent.mkdir(parents=True,exist_ok=True);data=source.read(entry)
        if target==dest/"control.lua":data+=b"\nrequire(\"hyper_fixture_helper\")\n"
        target.write_bytes(data)
shutil.copyfile(root/"helper.lua",dest/"hyper_fixture_helper.lua")
shutil.copytree(root/"mod",mods/"hyper-recipe-resolver-poc_0.0.1")
entries.extend([{"name":"factoryplanner","enabled":True},{"name":"hyper-recipe-resolver-poc","enabled":True}])
(mods/"mod-list.json").write_text(json.dumps({"mods":entries}))
out=run/"write-data";out.mkdir();config=run/"config.ini"
config.write_text("[path]\nread-data=C:/Program Files (x86)/Steam/steamapps/common/Factorio/data\nwrite-data="+out.as_posix()+"\n")
print("Run directory:",run,flush=True)
result=subprocess.run([str(exe),"--config",str(config),"--mod-directory",str(mods),"--test-scenario","hyper-recipe-resolver-poc/probe","--test-ticks","100"],check=False)
logpath=out/"factorio-current.log";log=logpath.read_text(encoding="utf-8",errors="replace") if logpath.exists() else ""
if result.returncode or "Test passed" not in log or "HYPER_RECIPE_RESOLVER_ASSERTIONS passed" not in log: raise SystemExit("Test failed; inspect "+str(logpath))
print("Test passed")
