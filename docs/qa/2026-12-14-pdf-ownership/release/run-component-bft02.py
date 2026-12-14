import pathlib,hashlib,json,subprocess,os,shutil,re,time,datetime,signal,resource
root=pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-ownership-7f1757a3')
fixture=root/'fixture';ev=root/'evidence'
manifest=json.loads((fixture/'manifest.json').read_text())
for entry in manifest['files']:
 p=fixture/entry['path']
 assert p.stat().st_size==entry['bytes'] and hashlib.sha256(p.read_bytes()).hexdigest()==entry['sha256'],entry
assert hashlib.sha256((fixture/'Sources/OwnershipHost.swift').read_bytes()).hexdigest()=='a58c1b69fb45b0e512ac6cca99f859875d00db129be45bc0adbff99c5652082a'
(ev/'fixture-host-before-scene.swift').write_bytes((fixture/'Sources/OwnershipHost.swift').read_bytes())
(ev/'fixture-project-before-scene.yml').write_bytes((fixture/'project.yml').read_bytes())
(ev/'fixture-manifest-before-scene.json').write_bytes((fixture/'manifest.json').read_bytes())
(fixture/'Sources/OwnershipHost.swift').write_text("import UIKit\n\n@main\n@MainActor\nfinal class OwnershipHostAppDelegate: UIResponder, UIApplicationDelegate {\n    func application(_ application: UIApplication,\n                     configurationForConnecting session: UISceneSession,\n                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {\n        let configuration = UISceneConfiguration(name: \"Ownership\", sessionRole: session.role)\n        configuration.delegateClass = OwnershipHostSceneDelegate.self\n        return configuration\n    }\n}\n\n@MainActor\nfinal class OwnershipHostSceneDelegate: UIResponder, UIWindowSceneDelegate {\n    var window: UIWindow?\n    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,\n               options connectionOptions: UIScene.ConnectionOptions) {\n        guard let windowScene = scene as? UIWindowScene else { return }\n        let window = UIWindow(windowScene: windowScene)\n        window.rootViewController = UIViewController()\n        window.makeKeyAndVisible()\n        self.window = window\n    }\n}\n")
s=(fixture/'project.yml').read_text();assert s.count('        UILaunchScreen: {}\n')==1
s=s.replace('        UILaunchScreen: {}\n','        UILaunchScreen: {}\n'+"        UIApplicationSceneManifest:\n          UIApplicationSupportsMultipleScenes: false\n          UISceneConfigurations:\n            UIWindowSceneSessionRoleApplication:\n              - UISceneConfigurationName: Ownership\n                UISceneDelegateClassName: \"$(PRODUCT_MODULE_NAME).OwnershipHostSceneDelegate\"\n")
(fixture/'project.yml').write_text(s)
for entry in manifest['files']:
 if entry['path'] in ['Sources/OwnershipHost.swift','project.yml']:
  p=fixture/entry['path'];entry.update(bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest())
manifest['fixture_host_revision']=2
manifest['fixture_host_change']='Adopt required real UIKit UIScene lifecycle; no product or test source changes'
(fixture/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2))
(root/'run-component-bft02.py').write_text(pathlib.Path(__file__).read_text())
xcodegen=next((str(p)for p in [pathlib.Path('/opt/homebrew/bin/xcodegen'),pathlib.Path('/usr/local/bin/xcodegen')]if p.exists()),None)
assert xcodegen,'original XcodeGen missing'
r=subprocess.run([xcodegen,'generate','--spec',str(fixture/'project.yml')],cwd=fixture,text=True,capture_output=True,timeout=30)
(ev/'xcodegen02.log').write_text(r.stdout+r.stderr);assert r.returncode==0,r.stdout+r.stderr
vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=6)
page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
avail=sum(int(re.search(re.escape(n)+r':\s+(\d+)',vm).group(1))for n in ['Pages free','Pages inactive','Pages speculative'])*page
free=shutil.disk_usage(root).free
assert avail>=3*1024**3 and free>=4*1024**3,(avail,free)
manager=str(pathlib.Path.home()/'.local/share/mac-storage/mac_storage.py')
base=['/usr/bin/python3',manager,'--workspace',str(fixture),'--project','VReader','--profile','pdf-ownership-Release-Onone']
plan=json.loads(subprocess.check_output(base[:2]+['plan']+base[2:],text=True,timeout=15))
(ev/'storage-plan.json').write_text(json.dumps(plan,indent=2))
args=['-project','VReaderPDFOwnership.xcodeproj','-scheme','PDFOwnership','-configuration','Release','-destination','generic/platform=iOS Simulator','-jobs','2','-parallel-testing-enabled','NO','-resultBundlePath',str(ev/'component-bft02.xcresult'),'ENABLE_TESTABILITY=YES','SWIFT_OPTIMIZATION_LEVEL=-Onone','SWIFT_ACTIVE_COMPILATION_CONDITIONS=','ONLY_ACTIVE_ARCH=YES','ARCHS=arm64','CODE_SIGNING_ALLOWED=NO','build-for-testing']
cmd=base[:2]+['build']+base[2:]+['--need-gib','1','--margin-gib','3','--']+args
receipt={'scope':manifest['scope'],'source_commit':manifest['source_commit'],'source_inputs':manifest['source_inputs'],'controller_pid':os.getpid(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'forecast':{'ram_bytes':2*1024**3,'new_bytes':1024**3,'max_wall_seconds':300},'available_reclaimable_before':avail,'disk_free_before':free,'command':cmd,'plan':plan}
out=ev/'component-bft02.log';t0=time.monotonic()
with out.open('wb')as f:
 p=subprocess.Popen(cmd,cwd=fixture,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
 receipt.update(child_pid=p.pid,child_pgid=os.getpgid(p.pid),child_identity=subprocess.check_output(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True))
 (ev/'component-bft02-running.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
 print(json.dumps({'entered':receipt['started'],'pid':p.pid,'pgid':p.pid}),flush=True)
 try:rc=p.wait(timeout=300)
 except subprocess.TimeoutExpired:
  receipt['timed_out']=True;os.killpg(p.pid,signal.SIGTERM)
  try:rc=p.wait(timeout=10)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=5)
receipt.update(exit_code=rc,elapsed_seconds=round(time.monotonic()-t0,3),finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),max_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,disk_free_after=shutil.disk_usage(root).free,log_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),tail=[l[:500]for l in out.read_text(errors='replace').splitlines()[-20:]],xctestruns=[str(p)for p in pathlib.Path(plan['derived']).glob('Build/Products/*.xctestrun')])
receipt['source_unchanged']=all(hashlib.sha256((fixture/e['destination']).read_bytes()).hexdigest()==e['sha256'] for e in manifest['source_inputs'])
receipt['process_identity_after']=subprocess.run(['/bin/ps','-p',str(p.pid),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True,capture_output=True).stdout
(ev/'component-bft02-result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2))
print(json.dumps(receipt,ensure_ascii=False),flush=True)
raise SystemExit(rc or (0 if receipt['source_unchanged'] else 73))
