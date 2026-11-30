from pathlib import Path
import shutil, subprocess, sys, uuid
root=Path(__file__).resolve().parent
exe=Path(r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe")
mode=sys.argv[1] if len(sys.argv)>1 else "normal"
if mode not in ("normal","blackout"): raise SystemExit("invalid mode")
run=root/"runs"/uuid.uuid4().hex; mods=run/"mods"; mods.mkdir(parents=True)
shutil.copytree(root/"mod",mods/"hyper-timed-chain_0.0.1")
(mods/"mod-list.json").write_text('{"mods":[{"name":"base","enabled":true},{"name":"space-age","enabled":false},{"name":"hyper-timed-chain","enabled":true}]}',encoding="utf-8")
write=run/"runtime";write.mkdir(); config=run/"config.ini"
config.write_text("[path]\nread-data=C:/Program Files (x86)/Steam/steamapps/common/Factorio/data\nwrite-data="+write.as_posix()+"\n",encoding="ascii")
p=subprocess.run([str(exe),"--config",str(config),"--mod-directory",str(mods),"--test-scenario","hyper-timed-chain/compare","--test-arg",mode,"--test-ticks","650"],check=False)
logpath=write/"factorio-current.log";log=logpath.read_text(encoding="utf-8",errors="replace") if logpath.exists() else ""
print("Run directory:",run)
for line in log.splitlines():
 if "HYPER_TIMED" in line or "Test passed" in line or "Error" in line: print(line)
if p.returncode or "Test passed" not in log or "HYPER_TIMED_ASSERTIONS_PASSED" not in log: raise SystemExit("Test failed or did not finish")
