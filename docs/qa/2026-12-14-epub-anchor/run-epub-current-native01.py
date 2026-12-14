import pathlib, json, subprocess, hashlib, os, re, time, datetime, shutil, signal, resource

root = pathlib.Path('/Users/m1/builds/vreader-omer-v5-epub-anchor-7f1757a3')
fixture = root / 'current'
ev = root / 'evidence'
controller_copy = root / 'run-epub-current-native01.py'
assert not controller_copy.exists()
controller_copy.write_text(pathlib.Path(__file__).read_text())
t0 = time.monotonic()
owner = json.loads((pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-ownership-7f1757a3') / 'owned-simulator.json').read_text())
udid = owner['udid']
assert udid == '6957EB1B-8EB7-40C9-AAC6-93C4F1A49EE6' and owner['name'] == 'VReader-Omer-PDFOwnership-V5-7f1757a3'
receipt = {'controller_pid': os.getpid(), 'started': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'forecast': {'ram_bytes': 4 * 1024**3, 'new_bytes': 2 * 1024**3, 'max_wall_seconds': 300}, 'simulator': {'udid': udid, 'name': owner['name'], 'runtime': 'com.apple.CoreSimulator.SimRuntime.iOS-27-2', 'build': '24B8117'}, 'tests_started': False}
(root / 'epub-current-native01-profile.json').write_text(json.dumps({'phase': 'EPUB current native WK/JSC acceptance component', 'controller_pid': os.getpid(), 'controller_path': str(controller_copy), 'controller_sha256': hashlib.sha256(controller_copy.read_bytes()).hexdigest(), 'own_ram_gib': 4, 'own_new_gib': 2, 'timeout_seconds': 300, 'started': receipt['started']}, indent=2))
def remaining(reserve=45):
    return max(1, 300 - reserve - (time.monotonic() - t0))
def run(cmd, seconds=30, **kwargs):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=min(seconds, remaining()), **kwargs)

rc = 125
child = None
manifest = None
try:
    for name in ['epub-current-native01.log', 'epub-current-native01-wrapper.log', 'epub-current-native01.xcresult', 'epub-current-native01-running.json', 'epub-current-native01-result.json']:
        assert not (ev / name).exists(), name
    bft = json.loads((ev / 'epub-current-bft01-result.json').read_text())
    assert bft['exit_code'] == 0 and bft['source_unchanged'] and bft['debug_compilation_observed'] and len(bft['xctestruns']) == 1
    for pid in [bft['controller_pid'], bft['child_pid']]:
        try:
            os.kill(pid, 0)
            raise RuntimeError('previous exact owned process still present: ' + str(pid))
        except ProcessLookupError:
            pass
    try:
        os.killpg(bft['child_pgid'], 0)
        raise RuntimeError('previous exact owned process group still present')
    except ProcessLookupError:
        pass
    closure = {'at': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'controller_pid_absent': bft['controller_pid'], 'child_pid_absent': bft['child_pid'], 'child_pgid_absent': bft['child_pgid'], 'remaining_ram_bytes': 0, 'remaining_new_bytes': 0}
    (ev / 'epub-current-bft01-native-entry-closure.json').write_text(json.dumps(closure, indent=2))
    manifest = json.loads((fixture / 'manifest.json').read_text())
    assert manifest['source_commit'] == 'a99bb4e37222a9e71bc0fd6bb375daa74789efdd' and manifest['no_product_changes'] and manifest['test_function_count'] == 18 and manifest['variant'] == 'current' and manifest['production_files'] == 10
    for entry in manifest['source_inputs']:
        assert hashlib.sha256((fixture / entry['destination']).read_bytes()).hexdigest() == entry['sha256'], entry
    xct = pathlib.Path(bft['xctestruns'][0])
    assert xct.is_file()
    runner = fixture / 'tools/run-tests-owned-no-validation-bypass.sh'
    assert hashlib.sha256(runner.read_bytes()).hexdigest() == '4716710fb9fce89001219830f43c18574ca16c603c045e2cb4a85768e414b70c'
    selectors = ['vreaderTests']
    receipt['prior_bft_physical_closure'] = closure
    receipt.update(scope=manifest['scope'], source_commit=manifest['source_commit'], source_kind='Current production a4844113 generator and whole original dependency files; identical new WK tests and original JSC tests', test_files=[entry['path'] for entry in manifest['source_inputs'] if entry['path'].startswith('vreaderTests/')], test_function_count=18, xctestrun=str(xct), xctestrun_sha256=hashlib.sha256(xct.read_bytes()).hexdigest(), runner_sha256=hashlib.sha256(runner.read_bytes()).hexdigest(), selectors=selectors)
    vm = run(['/usr/bin/vm_stat'], 8)
    assert vm.returncode == 0
    page = int(re.search(r'page size of (\d+) bytes', vm.stdout).group(1))
    available = sum(int(re.search(re.escape(name) + r':\s+(\d+)', vm.stdout).group(1)) for name in ['Pages free', 'Pages inactive', 'Pages speculative']) * page
    free = shutil.disk_usage(root).free
    pressure = run(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'], 5)
    assert pressure.returncode == 0
    peer_root = pathlib.Path('/Users/m1/builds/hanlin-openui-recovery-daniel-v5-c82b4f9b')
    peer = peer_root / 'component-02-profile.json'
    peer_hash = hashlib.sha256(peer.read_bytes()).hexdigest()
    assert peer_hash == '7dd4445c7909b7d637c1c6468c8c08663c0237b2836c5660ee23793d220c82b6'
    profile = json.loads(peer.read_text())
    daniel_result_path = peer_root / 'component-02/result.json'
    assert hashlib.sha256(daniel_result_path.read_bytes()).hexdigest() == 'a5aa6770e919383d93fe0bf77e653ccf59327e3c592fd6767c87409b1b8d0bba'
    daniel_result = json.loads(daniel_result_path.read_text())
    assert daniel_result['remaining_owned_processes'] == []
    gsd_result_path = pathlib.Path('/Users/m1/builds/gsd-workspace-routing-naama-v5-c82b4f9b/bft-result.json')
    gsd_result = json.loads(gsd_result_path.read_text())
    assert gsd_result['exit'] == 0 and gsd_result['source_sha'] == 'fa54d40dc0463e52bf7c5b35144f940d9c36fc6b'
    closed_pids = [19118, 19150, 15611, 15614, 20442, 20475, 17961]
    for closed_pid in closed_pids:
        try:
            os.kill(closed_pid, 0)
            raise RuntimeError('previous peer/own exact process still present: ' + str(closed_pid))
        except ProcessLookupError:
            pass
    held_keys = ['YaelRuby', 'Gilad', 'Shira', 'CoreM', 'UnattributedStorageAllowance']
    held = {key: profile['peers'][key] for key in held_keys}
    held_ram_gib = sum(p['ram_gib'] for p in held.values())
    held_new_gib = sum(p['new_gib'] for p in held.values())
    maya_dispatch_path = pathlib.Path('/Users/m1/builds/otz-maya-v5-background-query-7f1757a3-attempt01/TYPECHECK02-DISPATCH.json')
    maya_dispatch_sha = hashlib.sha256(maya_dispatch_path.read_bytes()).hexdigest()
    assert maya_dispatch_sha == 'be7ad66a220e3840d839ca1d9834a3e945f247c6fddeed6c96bbe070d0130148'
    maya_dispatch = json.loads(maya_dispatch_path.read_text())
    assert maya_dispatch['forecast'] == {'RAM': 2 * 1024**3, 'NEW': 512 * 1024**2} and maya_dispatch['whole_seconds'] == 180
    receipt['maya_original_dispatch'] = {'path': str(maya_dispatch_path), 'sha256': maya_dispatch_sha, 'value': maya_dispatch}
    maya_closure_path = maya_dispatch_path.parent / 'TYPECHECK02-INDEPENDENT-CLOSURE.json'
    assert hashlib.sha256(maya_closure_path.read_bytes()).hexdigest() == '4cac42d98b83066f8808fa92e0cf8fc79d2439b6f761d88b10dbb786777ae04e'
    maya_closure = json.loads(maya_closure_path.read_text())
    assert maya_closure['physical_process_return'] and maya_closure['future_RAM'] == 0 and maya_closure['future_NEW'] == 0
    assert all(not x['matching_identities'] and not x['remaining_groups'] and not x['carrier_pid_present'] for x in maya_closure['observations'])
    receipt['maya_physical_closure'] = {'path': str(maya_closure_path), 'sha256': hashlib.sha256(maya_closure_path.read_bytes()).hexdigest(), 'at': maya_closure['at'], 'future_RAM': 0, 'future_NEW': 0}
    maya_ram_gib, maya_new_gib = 0, 0
    required_ram = int((4 + 3 + 2 + held_ram_gib + maya_ram_gib) * 1024**3)
    required_new = int((2 + 3 + held_new_gib + maya_new_gib) * 1024**3)
    peer_proof = {'at': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'profile_path': str(peer), 'profile_sha256': peer_hash,
        'daniel_terminal': daniel_result, 'gsd_terminal': gsd_result, 'absent_exact_pids': closed_pids,
        'retained_other_allowances': held, 'maya_actual_closed': {'ram_gib': 0, 'new_gib': 0},
        'noam': 'Both baselineM4 and candidateMac2 closed; owner message19:59:26 declares0/0, no further native phase during Git handoff',
        'cherri': 'Previously observed controller20442/xcode20475 absent; fresh20:01 process snapshot has no Apple phase'}
    (ev / 'epub-current-native-peer-entry01.json').write_text(json.dumps(peer_proof, indent=2))
    receipt.update(available_reclaimable_before=available, disk_free_before=free, memory_pressure_before=pressure.stdout.strip(), join={
        'peer_profile_sha256': peer_hash, 'closed_peers': ['Daniel component02', 'GSD BFT', 'Cherri observed native phase', 'Noam Stamp'],
        'retained_other_allowances': held, 'maya_remaining_ram_bytes': 0, 'maya_remaining_new_bytes': 0,
        'own_ram_bytes': 4 * 1024**3, 'os_margin_bytes': 3 * 1024**3, 'other_future_growth_bytes': 2 * 1024**3,
        'required_ram_bytes': required_ram, 'required_disk_bytes': required_new,
        'rationale': 'Original own forecast/margins unchanged. Closed phases removed only after terminal receipts and exact PID absence. Other inherited allowances retained conservatively. Maya typecheck02 independently closed with source-pinned receipt; no active allocation inferred.'})
    assert available >= required_ram and free >= required_new and pressure.stdout.strip() == '1', (available, free, required_ram, required_new, pressure.stdout)
    boot = run(['/usr/bin/xcrun', 'simctl', 'boot', udid], 35)
    receipt['boot_request'] = {'exit_code': boot.returncode, 'output': boot.stdout + boot.stderr}
    assert boot.returncode == 0 or 'current state: Booted' in boot.stderr, receipt['boot_request']
    boot = run(['/usr/bin/xcrun', 'simctl', 'bootstatus', udid, '-b'], 90)
    receipt['boot_status'] = {'exit_code': boot.returncode, 'output': boot.stdout + boot.stderr}
    assert boot.returncode == 0
    assert remaining() > 60, 'insufficient original wall budget for tests'
    watchdog = int(min(150, remaining() - 25))
    log = ev / 'epub-current-native01.log'
    result = ev / 'epub-current-native01.xcresult'
    env = os.environ.copy()
    env.update({'TEST_UDID': udid, 'TEST_XCODEBUILD_ACTION': 'test-without-building', 'TEST_XCTESTRUN': str(xct), 'TEST_PROJECT': 'VReaderEPUBAnchor.xcodeproj', 'TEST_SCHEME': 'EPUBAnchor', 'TEST_CONFIGURATION': 'Debug', 'TEST_ENABLE_TESTABILITY': 'YES', 'TEST_ONLY_ACTIVE_ARCH': 'YES', 'TEST_RESULT_BUNDLE_PATH': str(result), 'TEST_LOG_PATH': str(log), 'TIMEOUT_SECS': str(watchdog), 'TEST_COLLECT_DIAGNOSTICS': 'on-failure'})
    with (ev / 'epub-current-native01-wrapper.log').open('xb') as output:
        child = subprocess.Popen(['/bin/bash', str(runner)] + selectors, cwd=fixture, env=env, stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
        receipt.update(tests_started=True, child_pid=child.pid, child_pgid=os.getpgid(child.pid), watchdog_seconds=watchdog)
        try:
            receipt['child_identity'] = run(['/bin/ps', '-p', str(child.pid), '-o', 'pid=,ppid=,pgid=,lstart=,command='], 8).stdout
        except subprocess.TimeoutExpired:
            receipt['child_identity'] = 'ps timeout8s; exact owned child from Popen'
        (ev / 'epub-current-native01-running.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
        print(json.dumps({'entered': receipt['started'], 'pid': child.pid, 'pgid': child.pid, 'udid': udid, 'forecast': receipt['forecast']}), flush=True)
        try:
            rc = child.wait(timeout=min(watchdog + 15, remaining(35)))
        except subprocess.TimeoutExpired:
            receipt['controller_timed_out'] = True
            os.killpg(child.pid, signal.SIGTERM)
            try:
                rc = child.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(child.pid, signal.SIGKILL)
                rc = child.wait(timeout=5)
    if log.exists():
        lines = log.read_text(errors='replace').splitlines()
        receipt.update(log_sha256=hashlib.sha256(log.read_bytes()).hexdigest(), anchor_measurements=[line for line in lines if 'VREADER_EPUB_WK_ANCHOR ' in line], setup_issue_lines=[line[:900] for line in lines if 'SETUP:' in line], test_lines=[line[:900] for line in lines if any(text in line for text in ['Test run with', 'Test ', 'recorded an issue', 'Expectation failed', 'TEST EXECUTE', 'TEST SUCCEEDED', 'TEST FAILED'])][-50:])
    if result.exists() and remaining() > 10:
        summary = run(['/usr/bin/xcrun', 'xcresulttool', 'get', 'test-results', 'summary', '--path', str(result)], 25)
        (ev / 'epub-current-native01-summary.json').write_text(summary.stdout)
        receipt['summary_exit_code'] = summary.returncode
        if summary.returncode == 0:
            receipt['test_summary'] = json.loads(summary.stdout)
    assert receipt['test_summary']['totalTestCount'] == 18 and receipt['test_summary']['skippedTests'] == 0, receipt.get('test_summary')
    receipt['control_is_current_product'] = True
    assert receipt['test_summary']['failedTests'] == 0 and receipt['test_summary']['passedTests'] == 18
    assert len(receipt.get('anchor_measurements', [])) == 14, 'all 14 real WebKit parameter cases must produce their original coordinate records'
    device_runs = receipt['test_summary']['devicesAndConfigurations']
    assert len(device_runs) == 1 and device_runs[0]['passedTests'] == 29 and device_runs[0]['failedTests'] == 0 and device_runs[0]['skippedTests'] == 0, 'original 29 parameterized invocations must all pass'
except Exception as ex:
    receipt['controller_error'] = str(ex)
    if rc == 0:
        rc = 125
finally:
    if child is not None and child.poll() is None:
        os.killpg(child.pid, signal.SIGTERM)
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            child.wait(timeout=5)
    try:
        shutdown = subprocess.run(['/usr/bin/xcrun', 'simctl', 'shutdown', udid], text=True, capture_output=True, timeout=min(45, max(1, 300 - (time.monotonic() - t0))))
        receipt['shutdown'] = {'exit_code': shutdown.returncode, 'output': shutdown.stdout + shutdown.stderr}
    except subprocess.TimeoutExpired:
        receipt['shutdown'] = {'timed_out': True, 'terminal_state': 'unverified'}
receipt['source_unchanged'] = manifest is not None and all(hashlib.sha256((fixture / entry['destination']).read_bytes()).hexdigest() == entry['sha256'] for entry in manifest['source_inputs'])
receipt.update(exit_code=rc, elapsed_seconds=round(time.monotonic() - t0, 3), finished=datetime.datetime.now(datetime.timezone.utc).isoformat(), max_direct_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss, disk_free_after=shutil.disk_usage(root).free)
(ev / 'epub-current-native01-result.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
print(json.dumps(receipt, ensure_ascii=False), flush=True)
raise SystemExit(rc)
