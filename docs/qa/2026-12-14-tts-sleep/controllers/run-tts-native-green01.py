import pathlib,json,subprocess,hashlib,os,re,time,datetime,shutil,signal,resource
root=pathlib.Path('/Users/m1/builds/vreader-omer-v5-tts-7f1757a3');fixture=root/'fixture';ev=root/'evidence'
(root/'run-tts-native-green01.py').write_text(pathlib.Path(__file__).read_text())
t0=time.monotonic()
owner=json.loads((pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-ownership-7f1757a3')/'owned-simulator.json').read_text());udid=owner['udid']
assert udid=='6957EB1B-8EB7-40C9-AAC6-93C4F1A49EE6' and owner['name']=='VReader-Omer-PDFOwnership-V5-7f1757a3'
receipt={'scope':'Original TTS timing/state component:29 whole production files+exact original sentence-tokenizer;8 original test files/84 test definitions; no full-app/audio quality/ListenBar acceptance','source_commit':'13e4f3ced76fa4272c4fbaa0bfa9edb946522a67','controller_pid':os.getpid(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'forecast':{'ram_bytes':4*1024**3,'new_bytes':2*1024**3,'max_wall_seconds':300},'simulator':{'udid':owner['udid'],'name':owner['name'],'runtime':'com.apple.CoreSimulator.SimRuntime.iOS-27-2','build':'24B8117'},'tests_started':False}
def remaining(reserve=45):return max(1,300-reserve-(time.monotonic()-t0))
def run(cmd,seconds=30,**kw):return subprocess.run(cmd,text=True,capture_output=True,timeout=min(seconds,remaining()),**kw)
rc=125
try:
 for pid in [98904,99003]:
  try:os.kill(pid,0);raise RuntimeError("previous exact owned process still present:"+str(pid))
  except ProcessLookupError:pass
 (ev/'tts-green-bft02-closure.json').write_text(json.dumps({'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'controller_pid_absent':98904,'child_pid_absent':99003,'remaining_ram_bytes':0,'remaining_new_bytes':0}))
 bft=json.loads((ev/'tts-green-bft02-result.json').read_text());assert bft['exit_code']==0 and bft['source_unchanged'] and bft['debug_compilation_observed']
 manifest=json.loads((fixture/'manifest.json').read_text())
 receipt['candidate_product_changes']=manifest['product_changes']
 receipt['source_kind']='base commit plus two explicit product afterimages'
 for e in manifest['source_inputs']:assert hashlib.sha256((fixture/e['destination']).read_bytes()).hexdigest()==e['sha256']
 xct=pathlib.Path(bft['xctestruns'][0]);assert xct.is_file()
 runner=fixture/'tools/run-tests-owned-no-validation-bypass.sh'
 assert '-skipPackagePluginValidation' not in runner.read_text() and '-skipMacroValidation' not in runner.read_text()
 selectors=['vreaderTests']
 receipt['original_test_files']=[e['path'] for e in manifest['source_inputs'] if e['path'].startswith('vreaderTests/')]
 receipt['original_test_function_count']=manifest['test_function_count']
 receipt.update(xctestrun=str(xct),xctestrun_sha256=hashlib.sha256(xct.read_bytes()).hexdigest(),runner_sha256=hashlib.sha256(runner.read_bytes()).hexdigest(),selectors=selectors)
 vm=run(['/usr/bin/vm_stat'],8);assert vm.returncode==0
 page=int(re.search(r'page size of (\d+) bytes',vm.stdout).group(1))
 avail=sum(int(re.search(re.escape(n)+r':\s+(\d+)',vm.stdout).group(1))for n in ['Pages free','Pages inactive','Pages speculative'])*page
 free=shutil.disk_usage(root).free
 receipt.update(available_reclaimable_before=avail,disk_free_before=free)
 assert avail>=9*1024**3 and free>=6*1024**3,(avail,free)
 boot=run(['/usr/bin/xcrun','simctl','boot',udid],35)
 receipt['boot_request']={'exit_code':boot.returncode,'output':boot.stdout+boot.stderr}
 assert boot.returncode==0 or 'current state: Booted' in boot.stderr,receipt['boot_request']
 boot=run(['/usr/bin/xcrun','simctl','bootstatus',udid,'-b'],90)
 receipt['boot_status']={'exit_code':boot.returncode,'output':boot.stdout+boot.stderr};assert boot.returncode==0
 assert remaining()>60,'insufficient original wall budget for tests'
 watchdog=int(min(150,remaining()-25))
 log=ev/'tts-green-native01.log';result=ev/'tts-green-native01.xcresult'
 assert not log.exists() and not result.exists()
 env=os.environ.copy();env.update({'TEST_UDID':udid,'TEST_XCODEBUILD_ACTION':'test-without-building','TEST_XCTESTRUN':str(xct),'TEST_PROJECT':'VReaderTTSSleep.xcodeproj','TEST_SCHEME':'TTSSleep','TEST_CONFIGURATION':'Debug','TEST_ENABLE_TESTABILITY':'YES','TEST_ONLY_ACTIVE_ARCH':'YES','TEST_RESULT_BUNDLE_PATH':str(result),'TEST_LOG_PATH':str(log),'TIMEOUT_SECS':str(watchdog),'TEST_COLLECT_DIAGNOSTICS':'on-failure'})
 with (ev/'tts-green-native01-wrapper.log').open('wb')as f:
  p=subprocess.Popen(['/bin/bash',str(runner)]+selectors,cwd=fixture,env=env,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
  receipt.update(tests_started=True,child_pid=p.pid,child_pgid=os.getpgid(p.pid),child_identity=run(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],8).stdout,watchdog_seconds=watchdog)
  (ev/'tts-green-native01-running.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
  print(json.dumps({'entered':receipt['started'],'pid':p.pid,'pgid':p.pid,'udid':udid}),flush=True)
  try:rc=p.wait(timeout=min(watchdog+15,remaining(35)))
  except subprocess.TimeoutExpired:
   receipt['controller_timed_out']=True;os.killpg(p.pid,signal.SIGTERM)
   try:rc=p.wait(timeout=5)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=5)
 if log.exists():
  a=log.read_text(errors='replace').splitlines()
  receipt.update(log_sha256=hashlib.sha256(log.read_bytes()).hexdigest(),ownership_lines=[l for l in a if 'READR_PDF_OWNERSHIP' in l],test_lines=[l[:800]for l in a if any(x in l for x in ['Test run with','Test ','recorded an issue','Expectation failed','TEST EXECUTE','TEST SUCCEEDED','TEST FAILED'])][-45:])
 if result.exists() and remaining()>10:
  p=run(['/usr/bin/xcrun','xcresulttool','get','test-results','summary','--path',str(result)],25)
  (ev/'tts-green-native01-summary.json').write_text(p.stdout)
  receipt['summary_exit_code']=p.returncode
  if p.returncode==0:receipt['test_summary']=json.loads(p.stdout)
 if rc==0:
  assert receipt['test_summary']['totalTestCount']==84 and receipt['test_summary']['passedTests']==84 and receipt['test_summary']['failedTests']==0 and receipt['test_summary']['skippedTests']==0,receipt.get('test_summary')
except Exception as ex:
 receipt['controller_error']=str(ex)
 if rc==0:rc=125
finally:
 try:
  p=subprocess.run(['/usr/bin/xcrun','simctl','shutdown',udid],text=True,capture_output=True,timeout=min(45,max(1,300-(time.monotonic()-t0))))
  receipt['shutdown']={'exit_code':p.returncode,'output':p.stdout+p.stderr}
 except subprocess.TimeoutExpired:receipt['shutdown']={'timed_out':True,'terminal_state':'unverified'}
receipt['source_unchanged']=all(hashlib.sha256((fixture/e['destination']).read_bytes()).hexdigest()==e['sha256']for e in manifest['source_inputs'])
receipt.update(exit_code=rc,elapsed_seconds=round(time.monotonic()-t0,3),finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),max_direct_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,disk_free_after=shutil.disk_usage(root).free)
(ev/'tts-green-native01-result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
print(json.dumps(receipt,ensure_ascii=False),flush=True)
raise SystemExit(rc)
