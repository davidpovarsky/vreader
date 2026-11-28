#!/usr/bin/env bash
# Serial real-file acceptance for TXT, Markdown, PDF and native Kindle.
# Run after the main lane. Uses bundled fixtures when test-books are absent.
set -euo pipefail

python3 - <<'PY'
from pathlib import Path
import base64
import hashlib
import json
import os
import subprocess
import time
from urllib.parse import urlencode

repo = Path.cwd()
output = Path(os.environ.get('READR_FORMAT_OUTPUT_DIR',
    str(repo / 'build/readr-formats' / time.strftime('%Y%m%dT%H%M%SZ', time.gmtime()))))
output.mkdir(parents=True, exist_ok=False)
derived = repo / 'build/ReadrUIDerivedData'
app_path = derived / 'Build/Products/Debug-iphonesimulator/vreader.app'
bundle = 'com.vreader.app'
env = os.environ.copy()
udid = None
results = []

def run(args, log=None, check=True):
    if log:
        with Path(log).open('w') as handle:
            return subprocess.run(args, cwd=repo, env=env, stdout=handle,
                                  stderr=subprocess.STDOUT, check=check)
    return subprocess.run(args, cwd=repo, env=env, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=check)

def sim(*args):
    return run(['xcrun', 'simctl', *args]).stdout.strip()

def wait_for(predicate, label, seconds=35):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        value = predicate()
        if value:
            return value
        time.sleep(0.1)
    raise RuntimeError('Timed out waiting for ' + label)

def send(command, **params):
    url = 'vreader-debug://' + command
    if params:
        url += '?' + urlencode(params)
    sim('openurl', udid, url)

def read_after(command, filename, **params):
    source = cache / filename
    source.unlink(missing_ok=True)
    send(command, **params)
    wait_for(source.exists, filename)
    return json.loads(source.read_text())

def save_json(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')

commit = run(['git', 'rev-parse', 'HEAD']).stdout.strip()
(output / 'commit.txt').write_text(commit + '\n')
(output / 'toolchain.txt').write_text(run(['xcodebuild', '-version']).stdout)

try:
    runtimes = json.loads(sim('list', 'runtimes', '-j'))['runtimes']
    runtimes = [r for r in runtimes if r.get('isAvailable') and r['name'].startswith('iOS 27')]
    if not runtimes:
        raise RuntimeError('An available iOS 27 runtime is required')
    runtime = max(runtimes, key=lambda r: tuple(map(int, r['version'].split('.'))))
    types = json.loads(sim('list', 'devicetypes', '-j'))['devicetypes']
    device_type = next(d for d in types if d['name'] == 'iPhone 17 Pro')
    udid = sim('create', 'ReadrUI-format-acceptance', device_type['identifier'], runtime['identifier'])
    save_json(output / 'device.json', {'udid': udid, 'type': device_type, 'runtime': runtime})
    sim('boot', udid)
    sim('bootstatus', udid, '-b')
    sim('status_bar', udid, 'override', '--time', '9:41', '--batteryState', 'charged', '--batteryLevel', '100')

    run(['xcodebuild', 'build-for-testing', '-project', 'vreader.xcodeproj', '-scheme', 'vreader',
         '-configuration', 'Debug', '-destination', 'platform=iOS Simulator,id=' + udid,
         '-derivedDataPath', str(derived), '-clonedSourcePackagesDirPath', str(repo / 'build/SourcePackages'),
         '-skipPackagePluginValidation', '-skipMacroValidation', '-parallel-testing-enabled', 'NO',
         '-only-testing:vreaderUITests/ReadrInterfaceFormatTests', 'ENABLE_TESTABILITY=YES',
         'ONLY_ACTIVE_ARCH=YES', 'CODE_SIGNING_ALLOWED=NO', 'CODE_SIGNING_REQUIRED=NO',
         'CODE_SIGN_IDENTITY=', 'DEVELOPMENT_TEAM='], log=output / 'build.log')
    env.update(TEST_UDID=udid, TEST_CONFIGURATION='Debug', TEST_ENABLE_TESTABILITY='YES',
               TEST_ONLY_ACTIVE_ARCH='YES', TEST_XCODEBUILD_ACTION='test-without-building',
               TEST_COLLECT_DIAGNOSTICS='never', TEST_DERIVED_DATA_PATH=str(derived),
               TEST_CLONED_SOURCE_PACKAGES_DIR_PATH=str(repo / 'build/SourcePackages'), TIMEOUT_SECS='240')

    for fixture, format_name in [('war-and-peace', 'txt'), ('mini-markdown', 'md'),
                                  ('multi-page-pdf', 'pdf'), ('mini-azw3', 'azw3')]:
        lane = output / format_name
        lane.mkdir()
        print('READR-FORMAT START: ' + format_name, flush=True)
        # Only our app in our fresh simulator; no test is active during install.
        if results:
            sim('uninstall', udid, bundle)
        sim('install', udid, str(app_path))
        run(['bash', 'scripts/grant-debug-scheme-approval.sh', udid], log=lane / 'debug-scheme-approval.log')
        container = Path(sim('get_app_container', udid, bundle, 'data'))
        cache = container / 'Library/Caches/DebugBridge'
        imported = container / 'Library/Application Support/ImportedBooks'
        sim('launch', '--terminate-running-process', udid, bundle, '--uitesting',
            '--uitesting-no-seed', '--force-light', '--disable-kindle-convert')
        read_after('snapshot', 'before-seed.json', dest='before-seed.json')
        send('seed', fixture=fixture)
        files = wait_for(lambda: list(imported.glob('*.' + format_name)), 'real imported ' + format_name)
        if len(files) != 1:
            raise RuntimeError('Expected exactly one imported backing file: ' + repr(files))
        imported_file = files[0]
        parts = imported_file.stem.split('_')
        if len(parts) != 3 or parts[0] != format_name:
            raise RuntimeError('Unexpected imported filename: ' + imported_file.name)
        key = ':'.join(parts)
        original = repo / 'vreader/Resources/DebugFixtures' / (fixture + '.' + format_name)
        original_hash = hashlib.sha256(original.read_bytes()).hexdigest()
        imported_hash = hashlib.sha256(imported_file.read_bytes()).hexdigest()
        if original_hash != imported_hash or imported_file.stat().st_size != original.stat().st_size:
            raise RuntimeError('Imported backing file does not match the committed fixture')
        save_json(lane / 'fixture.json', {'fixture': fixture, 'format': format_name, 'key': key,
            'sha256': imported_hash, 'bytes': imported_file.stat().st_size,
            'fallbackReason': 'No gitignored real-book corpus exists in this isolated checkout'})

        ready = {}
        for attempt in range(3):
            send('open', bookId=key)
            token = format_name + '-' + str(attempt)
            ready = read_after('settle', 'ready-' + token + '.json', token=token)
            if not ready.get('error'):
                break
        save_json(lane / 'settle.json', ready)
        if ready.get('error') or ready.get('fingerprintKey') != key or ready.get('format') != format_name:
            raise RuntimeError('Reader did not settle on the expected real file: ' + json.dumps(ready))
        snapshot = read_after('snapshot', format_name + '-state.json', dest=format_name + '-state.json')
        save_json(lane / 'reader-state.json', snapshot)
        if snapshot.get('lastError') or snapshot.get('currentBookId') != key or snapshot.get('format') != format_name:
            raise RuntimeError('Reader snapshot mismatch: ' + json.dumps(snapshot))
        sim('io', udid, 'screenshot', str(lane / 'rendered-host.png'))

        if format_name == 'txt':
            text = read_after('txt-content', 'txt-rendered.json', dest='txt-rendered.json')
            save_json(lane / 'rendered-text.json', text)
            if not text.get('available') or len(text.get('text') or '') < 40:
                raise RuntimeError('TXT reader did not expose actual rendered text')
        if format_name == 'azw3':
            expression = "Array.from(document.querySelector('foliate-view')?.renderer?.getContents?.() ?? []).map(x => x.doc?.body?.innerText ?? '').join('\\n')"
            text = read_after('eval', 'eval-foliate.json', bridge='foliate',
                              js=base64.b64encode(expression.encode()).decode())
            save_json(lane / 'rendered-text.json', text)
            if text.get('error') or not isinstance(text.get('result'), str) or len(text['result']) < 20:
                raise RuntimeError('Kindle reader did not expose actual rendered text')

        sim('terminate', udid, bundle)
        result_path = lane / 'FormatTests.xcresult'
        env.update(TEST_LOG_PATH=str(lane / 'interface-tests.log'), TEST_RESULT_BUNDLE_PATH=str(result_path))
        test = run(['bash', 'scripts/run-tests.sh', 'vreaderUITests/ReadrInterfaceFormatTests'],
                   log=lane / 'test-wrapper.log', check=False)
        if result_path.exists():
            run(['xcrun', 'xcresulttool', 'export', 'attachments', '--path', str(result_path),
                 '--output-path', str(lane / 'screenshots')], log=lane / 'export.log', check=False)
            summary = run(['xcrun', 'xcresulttool', 'get', 'test-results', 'summary', '--path', str(result_path)])
            (lane / 'test-summary.json').write_text(summary.stdout)
        test_log = (lane / 'interface-tests.log').read_text()
        if test.returncode != 0 or "Test Suite 'ReadrInterfaceFormatTests' passed" not in test_log:
            raise RuntimeError('Format UI interaction failed or did not execute: ' + format_name)
        results.append({'format': format_name, 'fixture': fixture, 'result': 'passed', 'key': key})
        save_json(output / 'summary.json', {'commit': commit, 'formats': results})
        print('READR-FORMAT PASSED: ' + format_name, flush=True)
    print('READR-FORMATS RESULT: SUCCEEDED (four real backing files, chrome and Back actions)', flush=True)
except Exception as error:
    save_json(output / 'summary.json', {'commit': commit, 'formats': results, 'error': str(error)})
    raise
finally:
    if udid:
        run(['xcrun', 'simctl', 'shutdown', udid], check=False)
        run(['xcrun', 'simctl', 'delete', udid], check=False)
PY
