import pathlib,hashlib,json,subprocess,os,shutil,re,time,datetime,signal,resource
phase_start=time.monotonic()
root=pathlib.Path('/Users/m1/builds/vreader-omer-v5-nook-7f1757a3');fixture=root/'fixture';ev=root/'evidence'
(root/'run-nook-bft02.py').write_text(pathlib.Path(__file__).read_text())
manifest=json.loads((fixture/'manifest.json').read_text())
for e in manifest['files']:
 p=fixture/e['path'];assert p.stat().st_size==e['bytes'] and hashlib.sha256(p.read_bytes()).hexdigest()==e['sha256'],e
xcodegen=next(str(p)for p in [pathlib.Path('/opt/homebrew/bin/xcodegen'),pathlib.Path('/usr/local/bin/xcodegen')]if p.exists())
r=subprocess.run([xcodegen,'generate','--spec',str(fixture/'project.yml')],cwd=fixture,text=True,capture_output=True,timeout=30)
(ev/'xcodegen01.log').write_text(r.stdout+r.stderr);assert r.returncode==0,r.stdout+r.stderr
pins=fixture/'VReaderNookOwnership.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
pins.parent.mkdir(parents=True,exist_ok=True)
pins.write_bytes((fixture/'Original/Component-Package.resolved.json').read_bytes())
vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=8);page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
avail=sum(int(re.search(re.escape(n)+r':\s+(\d+)',vm).group(1))for n in ['Pages free','Pages inactive','Pages speculative'])*page
free=shutil.disk_usage(root).free
assert avail>=6*1024**3 and free>=7*1024**3,(avail,free)
manager=str(pathlib.Path.home()/'.local/share/mac-storage/mac_storage.py')
base=['/usr/bin/python3',manager,'--workspace',str(fixture),'--project','VReader','--profile','nook-ownership-Debug']
plan=json.loads(subprocess.check_output(base[:2]+['plan']+base[2:],text=True,timeout=60))
(ev/'storage-plan.json').write_text(json.dumps(plan,indent=2))
args=['-project','VReaderNookOwnership.xcodeproj','-scheme','NookOwnership','-configuration','Debug','-destination','generic/platform=iOS Simulator','-jobs','2','-parallel-testing-enabled','NO','-resultBundlePath',str(ev/'nook-bft02.xcresult'),'ENABLE_TESTABILITY=YES','ONLY_ACTIVE_ARCH=YES','ARCHS=arm64','CODE_SIGNING_ALLOWED=NO','build-for-testing']
cmd=base[:2]+['build']+base[2:]+['--need-gib','2','--margin-gib','3','--']+args
receipt={'scope':manifest['scope'],'candidate_tree':manifest['candidate_tree'],'nook_source_commit':manifest['nook_source_commit'],'source_inputs':manifest['source_inputs'],'controller_pid':os.getpid(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'forecast':{'ram_bytes':4*1024**3,'new_bytes':2*1024**3,'max_wall_seconds':600},'available_reclaimable_before':avail,'disk_free_before':free,'command':cmd,'plan':plan}
out=ev/'nook-bft02.log';t0=phase_start
with out.open('wb')as f:
 p=subprocess.Popen(cmd,cwd=fixture,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
 receipt.update(child_pid=p.pid,child_pgid=os.getpgid(p.pid),child_identity=subprocess.check_output(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True))
 (ev/'nook-bft02-running.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
 print(json.dumps({'entered':receipt['started'],'pid':p.pid,'pgid':p.pid}),flush=True)
 try:rc=p.wait(timeout=max(1,580-(time.monotonic()-t0)))
 except subprocess.TimeoutExpired:
  receipt['timed_out']=True;os.killpg(p.pid,signal.SIGTERM)
  try:rc=p.wait(timeout=10)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=5)
receipt.update(exit_code=rc,elapsed_seconds=round(time.monotonic()-t0,3),finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),max_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,disk_free_after=shutil.disk_usage(root).free,log_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),tail=[l[:800]for l in out.read_text(errors='replace').splitlines()[-35:]],errors=[l[:1000]for l in out.read_text(errors='replace').splitlines()if ': error:'in l][-40:],xctestruns=[str(p)for p in pathlib.Path(plan['derived']).glob('Build/Products/*.xctestrun')])
receipt['source_unchanged']=all(hashlib.sha256((fixture/e['destination']).read_bytes()).hexdigest()==e['sha256']for e in manifest['source_inputs'])
after=json.loads(pins.read_text())
receipt['pins_after']=after
receipt['expected_pin_states_unchanged']=sorted(after['pins'],key=lambda x:x['identity'])==sorted(manifest['component_expected_pins'],key=lambda x:x['identity'])
receipt['process_identity_after']=subprocess.run(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True,capture_output=True).stdout
(ev/'nook-bft02-result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
print(json.dumps(receipt,ensure_ascii=False),flush=True)
raise SystemExit(rc or(0 if receipt['source_unchanged']and receipt['expected_pin_states_unchanged'] else 73))
