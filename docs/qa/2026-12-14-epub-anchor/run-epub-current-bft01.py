import pathlib, hashlib, json, subprocess, os, shutil, re, time, datetime, signal, resource

t0 = time.monotonic()
root = pathlib.Path('/Users/m1/builds/vreader-omer-v5-epub-anchor-7f1757a3')
fixture = root / 'current'
ev = root / 'evidence'
controller_copy = root / 'run-epub-current-bft01.py'
assert not controller_copy.exists()
controller_copy.write_text(pathlib.Path(__file__).read_text())
receipt = {
    'controller_pid': os.getpid(), 'started': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'forecast': {'ram_bytes': 3 * 1024**3, 'new_bytes': 1024**3, 'max_wall_seconds': 360},
    'phase': 'EPUB current control build-for-testing',
}
profile_entry = {'phase': receipt['phase'], 'controller_pid': os.getpid(), 'controller_path': str(controller_copy), 'controller_sha256': hashlib.sha256(controller_copy.read_bytes()).hexdigest(), 'own_ram_gib': 3, 'own_new_gib': 1, 'timeout_seconds': 360, 'started': receipt['started']}
(root / 'epub-current-bft01-profile.json').write_text(json.dumps(profile_entry, indent=2))
def remaining(reserve=20):
    return max(1, 360 - reserve - (time.monotonic() - t0))
def run(cmd, seconds=30, **kwargs):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=min(seconds, remaining()), **kwargs)

p = None
rc = 125
try:
    for name in ['epub-current-bft01.log', 'epub-current-bft01.xcresult', 'epub-current-bft01-result.json', 'epub-current-bft01-running.json']:
        assert not (ev / name).exists(), name
    manifest = json.loads((fixture / 'manifest.json').read_text())
    assert manifest['source_commit'] == 'a99bb4e37222a9e71bc0fd6bb375daa74789efdd'
    assert manifest['no_product_changes'] and manifest['test_function_count'] == 18 and manifest['variant'] == 'current' and manifest['production_files'] == 10
    for entry in manifest['files']:
        file = fixture / entry['path']
        assert file.stat().st_size == entry['bytes'] and hashlib.sha256(file.read_bytes()).hexdigest() == entry['sha256'], entry
    receipt.update(scope=manifest['scope'], source_commit=manifest['source_commit'], source_inputs=manifest['source_inputs'], test_function_count=18)
    runner = pathlib.Path('/Users/m1/builds/vreader-omer-v5-pdf-ownership-7f1757a3/fixture/tools/run-tests-owned-no-validation-bypass.sh')
    assert hashlib.sha256(runner.read_bytes()).hexdigest() == '4716710fb9fce89001219830f43c18574ca16c603c045e2cb4a85768e414b70c'
    (fixture / 'tools').mkdir(exist_ok=True)
    shutil.copy2(runner, fixture / 'tools' / runner.name)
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
    required_ram = int((3 + 3 + 2 + held_ram_gib + maya_ram_gib) * 1024**3)
    required_new = int((1 + 3 + held_new_gib + maya_new_gib) * 1024**3)
    peer_proof = {'at': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'profile_path': str(peer), 'profile_sha256': peer_hash,
        'daniel_terminal': daniel_result, 'gsd_terminal': gsd_result, 'absent_exact_pids': closed_pids,
        'retained_other_allowances': held, 'maya_actual_closed': {'ram_gib': 0, 'new_gib': 0},
        'noam': 'Both baselineM4 and candidateMac2 closed; owner message19:59:26 declares0/0, no further native phase during Git handoff',
        'cherri': 'Previously observed controller20442/xcode20475 absent; fresh20:01 process snapshot has no Apple phase'}
    (ev / 'epub-current-peer-entry01.json').write_text(json.dumps(peer_proof, indent=2))
    receipt.update(available_reclaimable_before=available, disk_free_before=free, memory_pressure_before=pressure.stdout.strip(), join={
        'peer_profile_sha256': peer_hash, 'closed_peers': ['Daniel component02', 'GSD BFT', 'Cherri observed native phase', 'Noam Stamp'],
        'retained_other_allowances': held, 'maya_remaining_ram_bytes': 0, 'maya_remaining_new_bytes': 0,
        'own_ram_bytes': 3 * 1024**3, 'os_margin_bytes': 3 * 1024**3, 'other_future_growth_bytes': 2 * 1024**3,
        'required_ram_bytes': required_ram, 'required_disk_bytes': required_new,
        'rationale': 'Original own forecast/margins unchanged. Closed phases removed only after terminal receipts and exact PID absence. Other inherited allowances retained conservatively. Maya typecheck02 independently closed with source-pinned receipt; no active allocation inferred.'})
    assert available >= required_ram and free >= required_new and pressure.stdout.strip() == '1', (available, free, required_ram, required_new, pressure.stdout)
    xcodegen = next(str(path) for path in [pathlib.Path('/opt/homebrew/bin/xcodegen'), pathlib.Path('/usr/local/bin/xcodegen')] if path.exists())
    r = run([xcodegen, 'generate', '--spec', str(fixture / 'project.yml')], 30, cwd=fixture)
    (ev / 'epub-current-xcodegen01.log').write_text(r.stdout + r.stderr)
    assert r.returncode == 0, r.stdout + r.stderr
    manager = str(pathlib.Path.home() / '.local/share/mac-storage/mac_storage.py')
    base = ['/usr/bin/python3', manager, '--workspace', str(fixture), '--project', 'VReader', '--profile', 'epub-anchor-current-Debug']
    r = run(base[:2] + ['plan'] + base[2:], 60)
    assert r.returncode == 0, r.stdout + r.stderr
    plan = json.loads(r.stdout)
    (ev / 'epub-current-storage-plan01.json').write_text(json.dumps(plan, indent=2))
    args = ['-project', 'VReaderEPUBAnchor.xcodeproj', '-scheme', 'EPUBAnchor', '-configuration', 'Debug', '-destination', 'generic/platform=iOS Simulator', '-jobs', '2', '-parallel-testing-enabled', 'NO', '-resultBundlePath', str(ev / 'epub-current-bft01.xcresult'), 'ENABLE_TESTABILITY=YES', 'SWIFT_OPTIMIZATION_LEVEL=-Onone', 'ONLY_ACTIVE_ARCH=YES', 'ARCHS=arm64', 'CODE_SIGNING_ALLOWED=NO', 'build-for-testing']
    cmd = base[:2] + ['build'] + base[2:] + ['--need-gib', '1', '--margin-gib', '3', '--'] + args
    receipt.update(command=cmd, plan=plan)
    output = ev / 'epub-current-bft01.log'
    with output.open('xb') as log:
        p = subprocess.Popen(cmd, cwd=fixture, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        receipt.update(child_pid=p.pid, child_pgid=os.getpgid(p.pid))
        try:
            receipt['child_identity'] = run(['/bin/ps', '-p', str(p.pid), '-o', 'pid=,ppid=,pgid=,lstart=,command='], 5).stdout
        except subprocess.TimeoutExpired:
            receipt['child_identity'] = 'ps timeout5s; exact owned child from Popen'
        (ev / 'epub-current-bft01-running.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
        print(json.dumps({'entered': receipt['started'], 'pid': p.pid, 'pgid': p.pid, 'forecast': receipt['forecast']}), flush=True)
        try:
            rc = p.wait(timeout=remaining(20))
        except subprocess.TimeoutExpired:
            receipt['timed_out'] = True
            os.killpg(p.pid, signal.SIGTERM)
            try:
                rc = p.wait(timeout=8)
            except subprocess.TimeoutExpired:
                os.killpg(p.pid, signal.SIGKILL)
                rc = p.wait(timeout=5)
    logtext = output.read_text(errors='replace')
    receipt.update(log_sha256=hashlib.sha256(output.read_bytes()).hexdigest(), tail=[line[:700] for line in logtext.splitlines()[-20:]], errors=[line[:1000] for line in logtext.splitlines() if 'error:' in line][-25:], xctestruns=[str(path) for path in pathlib.Path(plan['derived']).glob('Build/Products/*.xctestrun')], debug_compilation_observed=bool(re.search(r'-D\s*DEBUG', logtext)), source_unchanged=all(hashlib.sha256((fixture / entry['destination']).read_bytes()).hexdigest() == entry['sha256'] for entry in manifest['source_inputs']))
    if rc == 0:
        assert receipt['source_unchanged'] and receipt['debug_compilation_observed'] and len(receipt['xctestruns']) == 1
except Exception as ex:
    receipt['controller_error'] = repr(ex)
    if rc == 0:
        rc = 125
finally:
    if p is not None and p.poll() is None:
        os.killpg(p.pid, signal.SIGTERM)
        try:
            p.wait(timeout=5)
        except subprocess.TimeoutExpired:
            os.killpg(p.pid, signal.SIGKILL)
            p.wait(timeout=5)
receipt.update(exit_code=rc, elapsed_seconds=round(time.monotonic() - t0, 3), finished=datetime.datetime.now(datetime.timezone.utc).isoformat(), max_direct_child_rss_bytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss, disk_free_after=shutil.disk_usage(root).free)
if p is not None:
    try:
        os.killpg(p.pid, 0)
        receipt['own_process_group_present'] = True
    except ProcessLookupError:
        receipt['own_process_group_present'] = False
(ev / 'epub-current-bft01-result.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
print(json.dumps({key: value for key, value in receipt.items() if key != 'source_inputs'}, ensure_ascii=False), flush=True)
raise SystemExit(rc)
