import pathlib,subprocess,datetime,json,hashlib,time,sys,shutil,os
root=pathlib.Path(__file__).resolve().parent
out=root/"unit-fallback01"
out.mkdir(exist_ok=False)
receipt={"started_at_utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "root":str(root),"budget":{"RAM_bytes":2147483648,"NEW_bytes":536870912,"whole_seconds":300},
 "boundary":"Exact original production sources and Swift Testing files in a Foundation-only package; not full app or iOS/PDF acceptance.",
 "inputs":{},"steps":[]}
for p in sorted((root/"suite").rglob("*.swift"))+[
 root/"fallback"/"main.swift",root/"SearchTokenizer.swift",root/"SearchTextNormalizer.swift",root/"PriorSearchTokenizer.swift"]:
 receipt["inputs"][str(p.relative_to(root))]={"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"bytes":p.stat().st_size}
def run(name,cmd,limit):
 begin=time.monotonic()
 p=subprocess.run(["/usr/bin/time","-l",*cmd],cwd=root,capture_output=True,text=True,timeout=limit)
 (out/(name+".stdout")).write_text(p.stdout);(out/(name+".stderr")).write_text(p.stderr)
 receipt["steps"].append({"name":name,"command":cmd,"returncode":p.returncode,"seconds":time.monotonic()-begin})
 p.check_returncode()
 return p
try:
 run("units",["xcrun","swift","test","--package-path",str(root/"suite"),"--scratch-path",str(root/"suite-build"),"--cache-path",str(root/"spm-cache"),"--disable-index-store","--jobs","1","-c","release"],180)
 run("compile-fallback",["xcrun","swiftc","-O","-module-cache-path",str(root/"module-cache"),str(root/"SearchTokenizer.swift"),str(root/"SearchTextNormalizer.swift"),str(root/"PriorSearchTokenizer.swift"),str(root/"fallback"/"main.swift"),"-o",str(out/"fallback-check")],45)
 p=run("fallback",[str(out/"fallback-check")],60)
 receipt["fallback"]=json.loads(p.stdout)
 receipt["status"]="PASSED_COMPONENT"
except Exception as error:
 receipt["status"]="FAILED";receipt["error"]=str(error)
finally:
 receipt["finished_at_utc"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
 receipt["disk_free_after"]=shutil.disk_usage(root).free
 receipt["owned_du_kib"]=subprocess.check_output(["du","-sk",str(root)],text=True).strip()
 (out/"receipt.json").write_text(json.dumps(receipt,indent=2,ensure_ascii=False)+"\n")
 print(json.dumps(receipt,ensure_ascii=False))
if receipt["status"]!="PASSED_COMPONENT":sys.exit(1)
