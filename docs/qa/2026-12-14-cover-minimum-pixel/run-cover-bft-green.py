import pathlib,hashlib,json,subprocess,os,shutil,re,time,datetime,signal,resource,tarfile
root=pathlib.Path('/Users/m1/builds/vreader-omer-v5-cover-7f1757a3');fixture=root/'fixture';ev=root/'evidence'
(root/'run-cover-bft-green.py').write_text(pathlib.Path(__file__).read_text())
manifest=json.loads((fixture/'manifest.json').read_text())
red=json.loads((ev/'cover-native-red01-result.json').read_text())
assert red['test_summary']['totalTestCount']==18 and red['test_summary']['failedTests']==2 and red['test_summary']['passedTests']==16
assert red['shutdown']['exit_code']==0
product=fixture/'Sources/CustomCoverStore.swift'
assert hashlib.sha256(product.read_bytes()).hexdigest()=='48b2e088b0234408ecebdccb712d80fd91f13d7d5d4082f948295693601e0b03'
candidate=root/'CustomCoverStore.green.swift'
assert hashlib.sha256(candidate.read_bytes()).hexdigest()=='46e8016d0d0e14f815cbcd6c4d19ecba0bb9f6528d163b807caa26feee728809'
(ev/'cover-manifest-red.json').write_text(json.dumps(manifest,indent=2))
product.write_bytes(candidate.read_bytes())
for e in manifest['source_inputs']:
 if e['destination']=='Sources/CustomCoverStore.swift':
  e['sha256']=hashlib.sha256(product.read_bytes()).hexdigest()
for e in manifest['files']:
 if e['path']=='Sources/CustomCoverStore.swift':
  e['sha256']=hashlib.sha256(product.read_bytes()).hexdigest();e['bytes']=product.stat().st_size
manifest['stage']='GREEN_CANDIDATE_AFTER_ACTUAL_18_TEST_RED_16_PASS_2_FAIL'
manifest['product_sha256']='c59db6717aa9a122fe3580ad1280b1603389bbec7459a6e0b64236f89b8241e6'
(fixture/'manifest.json').write_text(json.dumps(manifest,indent=2))
xcodegen=next(str(p)for p in [pathlib.Path('/opt/homebrew/bin/xcodegen'),pathlib.Path('/usr/local/bin/xcodegen')]if p.exists())
r=subprocess.run([xcodegen,'generate','--spec',str(fixture/'project.yml')],cwd=fixture,text=True,capture_output=True,timeout=30)
(ev/'xcodegen-green.log').write_text(r.stdout+r.stderr);assert r.returncode==0,r.stdout+r.stderr
vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=8);page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
avail=sum(int(re.search(re.escape(n)+r':\s+(\d+)',vm).group(1))for n in ['Pages free','Pages inactive','Pages speculative'])*page
free=shutil.disk_usage(root).free
assert avail>=4*1024**3 and free>=5*1024**3,(avail,free)
manager=str(pathlib.Path.home()/'.local/share/mac-storage/mac_storage.py')
base=['/usr/bin/python3',manager,'--workspace',str(fixture),'--project','VReader','--profile','cover-ownership-Release-Onone']
plan=json.loads(subprocess.check_output(base[:2]+['plan']+base[2:],text=True,timeout=15))
(ev/'storage-plan.json').write_text(json.dumps(plan,indent=2))
args=['-project','VReaderCoverOwnership.xcodeproj','-scheme','CoverOwnership','-configuration','Release','-destination','generic/platform=iOS Simulator','-jobs','2','-parallel-testing-enabled','NO','-resultBundlePath',str(ev/'cover-bft-green.xcresult'),'ENABLE_TESTABILITY=YES','SWIFT_OPTIMIZATION_LEVEL=-Onone','SWIFT_ACTIVE_COMPILATION_CONDITIONS=','ONLY_ACTIVE_ARCH=YES','ARCHS=arm64','CODE_SIGNING_ALLOWED=NO','build-for-testing']
cmd=base[:2]+['build']+base[2:]+['--need-gib','1','--margin-gib','3','--']+args
receipt={'scope':manifest['scope'],'source_commit':manifest['source_commit'],'source_inputs':manifest['source_inputs'],'controller_pid':os.getpid(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'forecast':{'ram_bytes':2*1024**3,'new_bytes':1024**3,'max_wall_seconds':300},'available_reclaimable_before':avail,'disk_free_before':free,'command':cmd,'plan':plan}
out=ev/'cover-bft-green.log';t0=time.monotonic()
with out.open('wb')as f:
 p=subprocess.Popen(cmd,cwd=fixture,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
 receipt.update(child_pid=p.pid,child_pgid=os.getpgid(p.pid),child_identity=subprocess.check_output(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True))
 (ev/'cover-bft-green-running.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
 print(json.dumps({'entered':receipt['started'],'pid':p.pid,'pgid':p.pid}),flush=True)
 try:rc=p.wait(timeout=280)
 except subprocess.TimeoutExpired:
  receipt['timed_out']=True;os.killpg(p.pid,signal.SIGTERM)
  try:rc=p.wait(timeout=10)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=5)
receipt.update(exit_code=rc,elapsed_seconds=round(time.monotonic()-t0,3),finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),max_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,disk_free_after=shutil.disk_usage(root).free,log_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),tail=[l[:500]for l in out.read_text(errors='replace').splitlines()[-20:]],xctestruns=[str(p)for p in pathlib.Path(plan['derived']).glob('Build/Products/*.xctestrun')])
receipt['source_unchanged']=all(hashlib.sha256((fixture/e['destination']).read_bytes()).hexdigest()==e['sha256']for e in manifest['source_inputs'])
receipt['process_identity_after']=subprocess.run(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True,capture_output=True).stdout
(ev/'cover-bft-green-result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
print(json.dumps(receipt,ensure_ascii=False),flush=True)
raise SystemExit(rc or(0 if receipt['source_unchanged']else 73))
