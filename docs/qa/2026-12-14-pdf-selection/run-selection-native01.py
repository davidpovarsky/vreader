import pathlib, json, subprocess, hashlib, os, re, time, datetime, shutil, signal, resource

root = pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-selection-7f1757a3')
fixture = root / 'fixture'
ev = root / 'evidence'
controller_copy = root / 'run-selection-native01.py'
assert not controller_copy.exists()
controller_copy.write_text(pathlib.Path(__file__).read_text())
t0 = time.monotonic()
owner = json.loads((pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-ownership-7f1757a3') / 'owned-simulator.json').read_text())
udid = owner['udid']
assert udid == '6957EB1B-8EB7-40C9-AAC6-93C4F1A49EE6' and owner['name'] == 'VReader-Omer-PDFOwnership-V5-7f1757a3'
receipt = {'controller_pid': os.getpid(), 'started': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'forecast': {'ram_bytes': 4 * 1024**3, 'new_bytes': 2 * 1024**3, 'max_wall_seconds': 300}, 'simulator': {'udid': udid, 'name': owner['name'], 'runtime': 'com.apple.CoreSimulator.SimRuntime.iOS-27-2', 'build': '24B8117'}, 'tests_started': False}
def remaining(reserve=45):
    return max(1, 300 - reserve - (time.monotonic() - t0))
def run(cmd, seconds=30, **kwargs):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=min(seconds, remaining()), **kwargs)

rc = 125
child = None
manifest = None
try:
    for name in ['selection-native01.log', 'selection-native01-wrapper.log', 'selection-native01.xcresult', 'selection-native01-running.json', 'selection-native01-result.json']:
        assert not (ev / name).exists(), name
    bft = json.loads((ev / 'selection-bft01-result.json').read_text())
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
    assert not (ev / 'selection-bft01-closure.json').exists()
    (ev / 'selection-bft01-closure.json').write_text(json.dumps(closure, indent=2))
    manifest = json.loads((fixture / 'manifest.json').read_text())
    assert manifest['source_commit'] == '969f63d3318a403e8b36ebd8cf27c4873af6ec01' and manifest['no_product_changes'] and manifest['test_function_count'] == 13
    for entry in manifest['source_inputs']:
        assert hashlib.sha256((fixture / entry['destination']).read_bytes()).hexdigest() == entry['sha256'], entry
    xct = pathlib.Path(bft['xctestruns'][0])
    assert xct.is_file()
    runner = fixture / 'tools/run-tests-owned-no-validation-bypass.sh'
    assert hashlib.sha256(runner.read_bytes()).hexdigest() == '4716710fb9fce89001219830f43c18574ca16c603c045e2cb4a85768e414b70c'
    selectors = ['vreaderTests']
    receipt.update(scope=manifest['scope'], source_commit=manifest['source_commit'], source_kind='Complete original files and exact original session-ID value prefix; no candidate product changes', original_test_files=[entry['path'] for entry in manifest['source_inputs'] if entry['path'].startswith('vreaderTests/')], original_test_function_count=13, xctestrun=str(xct), xctestrun_sha256=hashlib.sha256(xct.read_bytes()).hexdigest(), runner_sha256=hashlib.sha256(runner.read_bytes()).hexdigest(), selectors=selectors)
    vm = run(['/usr/bin/vm_stat'], 8)
    assert vm.returncode == 0
    page = int(re.search(r'page size of (\d+) bytes', vm.stdout).group(1))
    available = sum(int(re.search(re.escape(name) + r':\s+(\d+)', vm.stdout).group(1)) for name in ['Pages free', 'Pages inactive', 'Pages speculative']) * page
    free = shutil.disk_usage(root).free
    pressure = run(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'], 5)
    assert pressure.returncode == 0
    receipt.update(available_reclaimable_before=available, disk_free_before=free, memory_pressure_before=pressure.stdout.strip(), join={'own_ram_bytes': 4 * 1024**3, 'os_margin_bytes': 3 * 1024**3, 'other_future_growth_bytes': 2 * 1024**3, 'prior_own_bft': closure, 'peer_maya': 'No M4 allocation; separate Mac2 work. Live resident usage already subtracted from available memory.'})
    assert available >= 9 * 1024**3 and free >= 6 * 1024**3 and pressure.stdout.strip() == '1', (available, free, pressure.stdout)
    boot = run(['/usr/bin/xcrun', 'simctl', 'boot', udid], 35)
    receipt['boot_request'] = {'exit_code': boot.returncode, 'output': boot.stdout + boot.stderr}
    assert boot.returncode == 0 or 'current state: Booted' in boot.stderr, receipt['boot_request']
    boot = run(['/usr/bin/xcrun', 'simctl', 'bootstatus', udid, '-b'], 90)
    receipt['boot_status'] = {'exit_code': boot.returncode, 'output': boot.stdout + boot.stderr}
    assert boot.returncode == 0
    assert remaining() > 60, 'insufficient original wall budget for tests'
    watchdog = int(min(150, remaining() - 25))
    log = ev / 'selection-native01.log'
    result = ev / 'selection-native01.xcresult'
    env = os.environ.copy()
    env.update({'TEST_UDID': udid, 'TEST_XCODEBUILD_ACTION': 'test-without-building', 'TEST_XCTESTRUN': str(xct), 'TEST_PROJECT': 'VReaderPDFSelection.xcodeproj', 'TEST_SCHEME': 'PDFSelection', 'TEST_CONFIGURATION': 'Debug', 'TEST_ENABLE_TESTABILITY': 'YES', 'TEST_ONLY_ACTIVE_ARCH': 'YES', 'TEST_RESULT_BUNDLE_PATH': str(result), 'TEST_LOG_PATH': str(log), 'TIMEOUT_SECS': str(watchdog), 'TEST_COLLECT_DIAGNOSTICS': 'on-failure'})
    with (ev / 'selection-native01-wrapper.log').open('xb') as output:
        child = subprocess.Popen(['/bin/bash', str(runner)] + selectors, cwd=fixture, env=env, stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
        receipt.update(tests_started=True, child_pid=child.pid, child_pgid=os.getpgid(child.pid), watchdog_seconds=watchdog)
        try:
            receipt['child_identity'] = run(['/bin/ps', '-p', str(child.pid), '-o', 'pid=,ppid=,pgid=,lstart=,command='], 8).stdout
        except subprocess.TimeoutExpired:
            receipt['child_identity'] = 'ps timeout8s; exact owned child from Popen'
        (ev / 'selection-native01-running.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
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
        receipt.update(log_sha256=hashlib.sha256(log.read_bytes()).hexdigest(), test_lines=[line[:900] for line in lines if any(text in line for text in ['Test run with', 'Test ', 'recorded an issue', 'Expectation failed', 'TEST EXECUTE', 'TEST SUCCEEDED', 'TEST FAILED'])][-50:])
    if result.exists() and remaining() > 10:
        summary = run(['/usr/bin/xcrun', 'xcresulttool', 'get', 'test-results', 'summary', '--path', str(result)], 25)
        (ev / 'selection-native01-summary.json').write_text(summary.stdout)
        receipt['summary_exit_code'] = summary.returncode
        if summary.returncode == 0:
            receipt['test_summary'] = json.loads(summary.stdout)
    if rc == 0:
        assert receipt['test_summary']['totalTestCount'] == 13 and receipt['test_summary']['passedTests'] == 13 and receipt['test_summary']['failedTests'] == 0 and receipt['test_summary']['skippedTests'] == 0, receipt.get('test_summary')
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
(ev / 'selection-native01-result.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
print(json.dumps(receipt, ensure_ascii=False), flush=True)
raise SystemExit(rc)
