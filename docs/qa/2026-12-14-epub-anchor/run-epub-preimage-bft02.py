import pathlib, hashlib, json, subprocess, os, shutil, re, time, datetime, signal, resource

t0 = time.monotonic()
root = pathlib.Path('/Users/m1/builds/vreader-omer-v5-epub-anchor-7f1757a3')
fixture = root / 'preimage'
ev = root / 'evidence'
controller_copy = root / 'run-epub-preimage-bft02.py'
assert not controller_copy.exists()
controller_copy.write_text(pathlib.Path(__file__).read_text())
receipt = {
    'controller_pid': os.getpid(), 'started': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'forecast': {'ram_bytes': 3 * 1024**3, 'new_bytes': 1024**3, 'max_wall_seconds': 360},
    'phase': 'EPUB preimage control build-for-testing',
}
profile_entry = {'phase': receipt['phase'], 'controller_pid': os.getpid(), 'controller_path': str(controller_copy), 'controller_sha256': hashlib.sha256(controller_copy.read_bytes()).hexdigest(), 'own_ram_gib': 3, 'own_new_gib': 1, 'timeout_seconds': 360, 'started': receipt['started']}
(root / 'epub-preimage-bft02-profile.json').write_text(json.dumps(profile_entry, indent=2))
def remaining(reserve=20):
    return max(1, 360 - reserve - (time.monotonic() - t0))
def run(cmd, seconds=30, **kwargs):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=min(seconds, remaining()), **kwargs)

p = None
rc = 125
try:
    for name in ['epub-preimage-bft02.log', 'epub-preimage-bft02.xcresult', 'epub-preimage-bft02-result.json', 'epub-preimage-bft02-running.json']:
        assert not (ev / name).exists(), name
    manifest = json.loads((fixture / 'manifest.json').read_text())
    assert manifest['source_commit'] == 'a99bb4e37222a9e71bc0fd6bb375daa74789efdd'
    assert manifest['no_product_changes'] and manifest['test_function_count'] == 18 and manifest['variant'] == 'preimage'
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
    peer = pathlib.Path('/Users/m1/builds/hanlin-openui-recovery-daniel-v5-c82b4f9b/component-01-profile.json')
    peer_hash = hashlib.sha256(peer.read_bytes()).hexdigest()
    assert peer_hash == 'b8b7c1d7d858b97e80866f1211a22e2b092450a98e58ba381d50ba79a90d51ff'
    profile = json.loads(peer.read_text())
    peer_ram_gib = profile['own_ram_gib'] + sum(p['ram_gib'] for p in profile['peers'].values())
    peer_new_gib = profile['own_new_gib'] + sum(p['new_gib'] for p in profile['peers'].values())
    noam_closure = pathlib.Path('/Users/m1/builds/otz-noam-zayit-stamp-v5-7f1757a3-baseline01-mac1/INDEPENDENT-CLOSURE.json')
    assert hashlib.sha256(noam_closure.read_bytes()).hexdigest() == '2c5427e3662119143f032644adf4ec96b3f278c35ecb85f62a1828430598c275'
    (ev / 'epub-preimage-peer-profile-entry02.json').write_bytes(peer.read_bytes())
    (ev / 'epub-preimage-noam-closure-entry02.json').write_bytes(noam_closure.read_bytes())
    required_ram = int((3 + 3 + 2 + peer_ram_gib) * 1024**3)
    required_new = int((1 + 3 + peer_new_gib) * 1024**3)
    receipt.update(available_reclaimable_before=available, disk_free_before=free, memory_pressure_before=pressure.stdout.strip(), join={
        'peer_profile': str(peer), 'peer_profile_sha256': peer_hash,
        'peer_ram_future_bytes': int(peer_ram_gib * 1024**3), 'peer_new_future_bytes': int(peer_new_gib * 1024**3),
        'own_ram_bytes': 3 * 1024**3, 'os_margin_bytes': 3 * 1024**3, 'other_future_growth_bytes': 2 * 1024**3,
        'required_ram_bytes': required_ram, 'required_disk_bytes': required_new,
        'noam_closure_sha256': '2c5427e3662119143f032644adf4ec96b3f278c35ecb85f62a1828430598c275',
        'rationale': 'Daniel original6GiB/6GiB/900s profile plus all its declared peer allowances retained conservatively, without asserting those peers active. Noam actual baseline physically closed19:50:53. Live resident usage already subtracted from available memory.'})
    assert available >= required_ram and free >= required_new and pressure.stdout.strip() == '1', (available, free, required_ram, required_new, pressure.stdout)
    xcodegen = next(str(path) for path in [pathlib.Path('/opt/homebrew/bin/xcodegen'), pathlib.Path('/usr/local/bin/xcodegen')] if path.exists())
    r = run([xcodegen, 'generate', '--spec', str(fixture / 'project.yml')], 30, cwd=fixture)
    (ev / 'epub-preimage-xcodegen02.log').write_text(r.stdout + r.stderr)
    assert r.returncode == 0, r.stdout + r.stderr
    manager = str(pathlib.Path.home() / '.local/share/mac-storage/mac_storage.py')
    base = ['/usr/bin/python3', manager, '--workspace', str(fixture), '--project', 'VReader', '--profile', 'epub-anchor-preimage-Debug']
    r = run(base[:2] + ['plan'] + base[2:], 60)
    assert r.returncode == 0, r.stdout + r.stderr
    plan = json.loads(r.stdout)
    (ev / 'epub-preimage-storage-plan02.json').write_text(json.dumps(plan, indent=2))
    args = ['-project', 'VReaderEPUBAnchor.xcodeproj', '-scheme', 'EPUBAnchor', '-configuration', 'Debug', '-destination', 'generic/platform=iOS Simulator', '-jobs', '2', '-parallel-testing-enabled', 'NO', '-resultBundlePath', str(ev / 'epub-preimage-bft02.xcresult'), 'ENABLE_TESTABILITY=YES', 'SWIFT_OPTIMIZATION_LEVEL=-Onone', 'ONLY_ACTIVE_ARCH=YES', 'ARCHS=arm64', 'CODE_SIGNING_ALLOWED=NO', 'build-for-testing']
    cmd = base[:2] + ['build'] + base[2:] + ['--need-gib', '1', '--margin-gib', '3', '--'] + args
    receipt.update(command=cmd, plan=plan)
    output = ev / 'epub-preimage-bft02.log'
    with output.open('xb') as log:
        p = subprocess.Popen(cmd, cwd=fixture, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        receipt.update(child_pid=p.pid, child_pgid=os.getpgid(p.pid))
        try:
            receipt['child_identity'] = run(['/bin/ps', '-p', str(p.pid), '-o', 'pid=,ppid=,pgid=,lstart=,command='], 5).stdout
        except subprocess.TimeoutExpired:
            receipt['child_identity'] = 'ps timeout5s; exact owned child from Popen'
        (ev / 'epub-preimage-bft02-running.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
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
(ev / 'epub-preimage-bft02-result.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
print(json.dumps({key: value for key, value in receipt.items() if key != 'source_inputs'}, ensure_ascii=False), flush=True)
raise SystemExit(rc)
