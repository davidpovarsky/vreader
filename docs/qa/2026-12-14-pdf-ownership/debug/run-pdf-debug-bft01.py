import pathlib,hashlib,json,subprocess,os,shutil,re,time,datetime,signal,resource,tarfile
phase_start=time.monotonic()
root=pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-debug-7f1757a3');fixture=root/'fixture';ev=root/'evidence'
(root/'run-pdf-debug-bft01.py').write_text(pathlib.Path(__file__).read_text())
archive=root/'source.tar.gz'
assert hashlib.sha256(archive.read_bytes()).hexdigest()=='25e1c57b5771d91f5c2741795a45c6c6154fd5444565b4c0e7226ac4bb4e0b81'
assert not fixture.exists()
with tarfile.open(archive)as tf:
 for m in tf.getmembers():
  assert m.name.startswith('fixture') and '..'not in pathlib.PurePosixPath(m.name).parts and not m.issym()and not m.islnk()
 tf.extractall(root)
manifest=json.loads((fixture/'manifest.json').read_text())
for e in manifest['files']:
 p=fixture/e['path'];assert p.stat().st_size==e['bytes']and hashlib.sha256(p.read_bytes()).hexdigest()==e['sha256'],e
(root/'.storage-pin').write_text('ACTIVE Omer V5 original DEBUG component source/evidence preserve\n')
(fixture/'tools').mkdir()
runner=pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-ownership-7f1757a3/fixture/tools/run-tests-owned-no-validation-bypass.sh')
assert hashlib.sha256(runner.read_bytes()).hexdigest()=='4716710fb9fce89001219830f43c18574ca16c603c045e2cb4a85768e414b70c'
shutil.copy2(runner,fixture/'tools'/runner.name)
xcodegen=next(str(p)for p in [pathlib.Path('/opt/homebrew/bin/xcodegen'),pathlib.Path('/usr/local/bin/xcodegen')]if p.exists())
r=subprocess.run([xcodegen,'generate','--spec',str(fixture/'project.yml')],cwd=fixture,text=True,capture_output=True,timeout=30)
(ev/'xcodegen-debug01.log').write_text(r.stdout+r.stderr);assert r.returncode==0,r.stdout+r.stderr
vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=8);page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
avail=sum(int(re.search(re.escape(n)+r':\s+(\d+)',vm).group(1))for n in ['Pages free','Pages inactive','Pages speculative'])*page
free=shutil.disk_usage(root).free
assert avail>=4*1024**3 and free>=5*1024**3,(avail,free)
manager=str(pathlib.Path.home()/'.local/share/mac-storage/mac_storage.py')
base=['/usr/bin/python3',manager,'--workspace',str(fixture),'--project','VReader','--profile','pdf-ownership-Debug']
plan=json.loads(subprocess.check_output(base[:2]+['plan']+base[2:],text=True,timeout=45))
(ev/'storage-plan.json').write_text(json.dumps(plan,indent=2))
args=['-project','VReaderPDFDebugOwnership.xcodeproj','-scheme','PDFDebugOwnership','-configuration','Debug','-destination','generic/platform=iOS Simulator','-jobs','2','-parallel-testing-enabled','NO','-resultBundlePath',str(ev/'pdf-debug-bft01.xcresult'),'ENABLE_TESTABILITY=YES','SWIFT_OPTIMIZATION_LEVEL=-Onone','ONLY_ACTIVE_ARCH=YES','ARCHS=arm64','CODE_SIGNING_ALLOWED=NO','build-for-testing']
cmd=base[:2]+['build']+base[2:]+['--need-gib','1','--margin-gib','3','--']+args
receipt={'scope':manifest['scope'],'source_commit':manifest['source_commit'],'source_inputs':manifest['source_inputs'],'controller_pid':os.getpid(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'forecast':{'ram_bytes':2*1024**3,'new_bytes':1024**3,'max_wall_seconds':300},'available_reclaimable_before':avail,'disk_free_before':free,'command':cmd,'plan':plan}
out=ev/'pdf-debug-bft01.log';t0=phase_start
with out.open('wb')as f:
 p=subprocess.Popen(cmd,cwd=fixture,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
 receipt.update(child_pid=p.pid,child_pgid=os.getpgid(p.pid),child_identity=subprocess.check_output(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True))
 (ev/'pdf-debug-bft01-running.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
 print(json.dumps({'entered':receipt['started'],'pid':p.pid,'pgid':p.pid}),flush=True)
 try:rc=p.wait(timeout=max(1,280-(time.monotonic()-t0)))
 except subprocess.TimeoutExpired:
  receipt['timed_out']=True;os.killpg(p.pid,signal.SIGTERM)
  try:rc=p.wait(timeout=10)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=5)
receipt.update(exit_code=rc,elapsed_seconds=round(time.monotonic()-t0,3),finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),max_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,disk_free_after=shutil.disk_usage(root).free,log_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),tail=[l[:500]for l in out.read_text(errors='replace').splitlines()[-20:]],xctestruns=[str(p)for p in pathlib.Path(plan['derived']).glob('Build/Products/*.xctestrun')])
receipt['source_unchanged']=all(hashlib.sha256((fixture/e['destination']).read_bytes()).hexdigest()==e['sha256']for e in manifest['source_inputs'])
receipt['debug_compilation_observed']=bool(re.search(r'-D\s*DEBUG',out.read_text(errors='replace')))
receipt['process_identity_after']=subprocess.run(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True,capture_output=True).stdout
(ev/'pdf-debug-bft01-result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
print(json.dumps(receipt,ensure_ascii=False),flush=True)
raise SystemExit(rc or(0 if receipt['source_unchanged']else 73))
