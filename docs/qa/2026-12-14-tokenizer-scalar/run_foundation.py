import pathlib,subprocess,datetime,json,hashlib,time,os,sys,shutil
root=pathlib.Path(__file__).resolve().parent
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
receipt={"phase":sys.argv[1],"started_at_utc":started,"root":str(root),"budget":{"RAM_bytes":2147483648,"NEW_bytes":536870912,"whole_seconds":180},"inputs":{},"steps":[]}
files=["SearchTokenizer.swift","SearchTextNormalizer.swift","BaselineSearchTokenizer.swift","PriorSearchTokenizer.swift","MappedSearchTokenizer.swift","main.swift"]
for name in files:
 p=root/name;receipt["inputs"][name]={"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"bytes":p.stat().st_size}
receipt["disk_free_bytes"]=shutil.disk_usage(root).free
receipt["vm_stat"]=subprocess.check_output(["vm_stat"],text=True)
receipt["swap"]=subprocess.check_output(["sysctl","vm.swapusage"],text=True)
receipt["toolchain"]=subprocess.check_output(["xcrun","swiftc","--version"],text=True)
phase=sys.argv[1]
out=root/phase
out.mkdir(exist_ok=False)
try:
 cmd=["/usr/bin/time","-l","xcrun","swiftc","-O","-module-cache-path",str(root/"module-cache"),*files,"-o",str(out/"tokenizer-check")]
 begin=time.monotonic();p=subprocess.run(cmd,cwd=root,capture_output=True,text=True,timeout=90)
 (out/"compile.stdout").write_text(p.stdout);(out/"compile.stderr").write_text(p.stderr)
 receipt["steps"].append({"kind":"compile","command":cmd,"returncode":p.returncode,"seconds":time.monotonic()-begin})
 p.check_returncode()
 begin=time.monotonic();p=subprocess.run(["/usr/bin/time","-l",str(out/"tokenizer-check")],cwd=root,capture_output=True,text=True,timeout=75)
 (out/"run.stdout").write_text(p.stdout);(out/"run.stderr").write_text(p.stderr)
 receipt["steps"].append({"kind":"run","returncode":p.returncode,"seconds":time.monotonic()-begin})
 receipt["result"]=json.loads(p.stdout)
 p.check_returncode()
 receipt["status"]="PASSED_COMPONENT"
except Exception as error:
 receipt["status"]="FAILED";receipt["error"]=str(error)
finally:
 receipt["finished_at_utc"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
 receipt["disk_free_after"]=shutil.disk_usage(root).free
 (out/"receipt.json").write_text(json.dumps(receipt,indent=2,ensure_ascii=False)+"\n")
 print(json.dumps(receipt,ensure_ascii=False))
if receipt["status"]!="PASSED_COMPONENT":sys.exit(1)
