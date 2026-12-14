import pathlib,hashlib,json,subprocess,os,shutil,re,time,datetime,signal,resource,tarfile
t0=time.monotonic()
root=pathlib.Path("/Users/m1/builds/vreader-omer-v5-tts-7f1757a3");fixture=root/"fixture";ev=root/"evidence"
(ev).mkdir(parents=True,exist_ok=True)
(root/"run-tts-bft-green01.py").write_text(pathlib.Path(__file__).read_text())
receipt={"controller_pid":os.getpid(),"started":datetime.datetime.now(datetime.timezone.utc).isoformat(),"forecast":{"ram_bytes":3*1024**3,"new_bytes":1024**3,"max_wall_seconds":360},"phase":"TTS candidate GREEN build-for-testing"}
def remain(reserve=15): return max(1,360-reserve-(time.monotonic()-t0))
def run(cmd,seconds=30,**kw): return subprocess.run(cmd,text=True,capture_output=True,timeout=min(seconds,remain()),**kw)
p=None;rc=125
try:
 archive=root/"candidate-green.tar.gz"
 assert hashlib.sha256(archive.read_bytes()).hexdigest()=="b9b33caa30a58c131c807fde2dfc4a957fc408855362f23174e8bab15ddde13d"
 assert fixture.exists()
 red=json.loads((ev/"tts-red-native01-result.json").read_text())
 assert red["source_unchanged"] and red["test_summary"]["totalTestCount"]==84 and red["test_summary"]["failedTests"]==5 and red["test_summary"]["passedTests"]==79 and red["shutdown"]["exit_code"]==0
 for pid in [96982,97227]:
  try:os.kill(pid,0);raise RuntimeError("previous exact owned process still present:"+str(pid))
  except ProcessLookupError:pass
 try:os.killpg(97227,0);raise RuntimeError("previous exact owned PG still present")
 except ProcessLookupError:pass
 (ev/"tts-red-native01-closure.json").write_text(json.dumps({"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"controller_pid_absent":96982,"child_pid_absent":97227,"child_pgid_absent":97227,"remaining_ram_bytes":0,"remaining_new_bytes":0}))
 old=json.loads((fixture/"manifest.json").read_text())
 for entry in old["source_inputs"]:assert hashlib.sha256((fixture/entry["destination"]).read_bytes()).hexdigest()==entry["sha256"]
 backup=ev/"baseline-source";backup.mkdir(exist_ok=True)
 for name in ["ReadrNarrationController.swift","ReadrNarrationPlaybackSession.swift"]:
  shutil.copy2(fixture/"Sources"/name,backup/name)
 shutil.copy2(fixture/"manifest.json",ev/"manifest-red02.json")
 with tarfile.open(archive) as tf:
  for m in tf.getmembers():
   assert m.name.startswith("fixture") and ".." not in pathlib.PurePosixPath(m.name).parts and not m.issym() and not m.islnk()
  tf.extractall(root)
 manifest=json.loads((fixture/"manifest.json").read_text())
 for e in manifest["files"]:
  f=fixture/e["path"];assert f.stat().st_size==e["bytes"] and hashlib.sha256(f.read_bytes()).hexdigest()==e["sha256"],e
 receipt.update(scope=manifest["scope"],source_commit=manifest["source_commit"],source_inputs=manifest["source_inputs"],test_function_count=manifest["test_function_count"])
 (root/".storage-pin").write_text("ACTIVE Omer V5 TTS original source/RED-GREEN evidence preserve\n")
 (fixture/"tools").mkdir(exist_ok=True)
 runner=pathlib.Path("/Users/m1/builds/vreader-omer-v5-pdf-ownership-7f1757a3/fixture/tools/run-tests-owned-no-validation-bypass.sh")
 assert hashlib.sha256(runner.read_bytes()).hexdigest()=="4716710fb9fce89001219830f43c18574ca16c603c045e2cb4a85768e414b70c"
 shutil.copy2(runner,fixture/"tools"/runner.name)
 vm=run(["/usr/bin/vm_stat"],10);assert vm.returncode==0
 page=int(re.search(r"page size of (\d+) bytes",vm.stdout).group(1))
 avail=sum(int(re.search(re.escape(n)+r":\s+(\d+)",vm.stdout).group(1))for n in ["Pages free","Pages inactive","Pages speculative"])*page
 free=shutil.disk_usage(root).free
 pressure=run(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],5);assert pressure.returncode==0
 receipt.update(available_reclaimable_before=avail,disk_free_before=free,memory_pressure_before=pressure.stdout.strip(),join={"maya":"confirmed no active allocation18:37","own_ram_bytes":3*1024**3,"os_margin_bytes":3*1024**3,"other_future_growth_bytes":2*1024**3,"rationale":"Latest process read only rclone compiler/transfer family; foreign Cherri simulator live resident usage included in available memory. Reserve2GiB future growth."})
 assert avail>=8*1024**3 and free>=5*1024**3 and pressure.stdout.strip()=="1",(avail,free,pressure.stdout)
 xcodegen=next(str(q)for q in [pathlib.Path("/opt/homebrew/bin/xcodegen"),pathlib.Path("/usr/local/bin/xcodegen")]if q.exists())
 r=run([xcodegen,"generate","--spec",str(fixture/"project.yml")],30,cwd=fixture)
 (ev/"xcodegen-green01.log").write_text(r.stdout+r.stderr);assert r.returncode==0,r.stdout+r.stderr
 manager=str(pathlib.Path.home()/".local/share/mac-storage/mac_storage.py")
 base=["/usr/bin/python3",manager,"--workspace",str(fixture),"--project","VReader","--profile","tts-sleep-Debug"]
 r=run(base[:2]+["plan"]+base[2:],60);assert r.returncode==0,r.stdout+r.stderr
 plan=json.loads(r.stdout);(ev/"storage-plan.json").write_text(json.dumps(plan,indent=2))
 args=["-project","VReaderTTSSleep.xcodeproj","-scheme","TTSSleep","-configuration","Debug","-destination","generic/platform=iOS Simulator","-jobs","2","-parallel-testing-enabled","NO","-resultBundlePath",str(ev/"tts-red-bft01.xcresult"),"ENABLE_TESTABILITY=YES","SWIFT_OPTIMIZATION_LEVEL=-Onone","ONLY_ACTIVE_ARCH=YES","ARCHS=arm64","CODE_SIGNING_ALLOWED=NO","build-for-testing"]
 cmd=base[:2]+["build"]+base[2:]+["--need-gib","1","--margin-gib","3","--"]+args
 receipt.update(command=cmd,plan=plan)
 out=ev/"tts-red-bft01.log"
 with out.open("wb") as log:
  p=subprocess.Popen(cmd,cwd=fixture,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  receipt.update(child_pid=p.pid,child_pgid=os.getpgid(p.pid))
  try:receipt["child_identity"]=run(["/bin/ps","-p",str(p.pid),"-o","pid=,ppid=,pgid=,lstart=,command="],5).stdout
  except subprocess.TimeoutExpired:receipt["child_identity"]="ps timeout5s; exact owned child from Popen"
  (ev/"tts-red-bft01-running.json").write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
  print(json.dumps({"entered":receipt["started"],"pid":p.pid,"pgid":p.pid,"forecast":receipt["forecast"]}),flush=True)
  try:rc=p.wait(timeout=remain(20))
  except subprocess.TimeoutExpired:
   receipt["timed_out"]=True;os.killpg(p.pid,signal.SIGTERM)
   try:rc=p.wait(timeout=8)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=5)
 logtext=out.read_text(errors="replace")
 receipt.update(log_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),tail=[l[:700]for l in logtext.splitlines()[-25:]],errors=[l[:1000]for l in logtext.splitlines() if "error:" in l][-25:],xctestruns=[str(q)for q in pathlib.Path(plan["derived"]).glob("Build/Products/*.xctestrun")],debug_compilation_observed=bool(re.search(r"-D\s*DEBUG",logtext)),source_unchanged=all(hashlib.sha256((fixture/e["destination"]).read_bytes()).hexdigest()==e["sha256"]for e in manifest["source_inputs"]))
except Exception as ex:
 receipt["controller_error"]=repr(ex)
finally:
 if p is not None and p.poll() is None:
  os.killpg(p.pid,signal.SIGTERM)
  try:p.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait(timeout=5)
receipt.update(exit_code=rc,elapsed_seconds=round(time.monotonic()-t0,3),finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),max_direct_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,disk_free_after=shutil.disk_usage(root).free)
if p is not None:
 try:os.killpg(p.pid,0);receipt["own_process_group_present"]=True
 except ProcessLookupError:receipt["own_process_group_present"]=False
(ev/"tts-red-bft01-result.json").write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
print(json.dumps({k:v for k,v in receipt.items() if k!="source_inputs"},ensure_ascii=False),flush=True)
raise SystemExit(rc or(0 if receipt.get("source_unchanged")else 73))
