#!/bin/bash
# The app imports AI_Hanlin and the hosted unit tests import the app.
set -eu
cd "$(dirname "$0")/../.."
python3 - <<'PY'
from pathlib import Path
import re
spec = Path('project.yml').read_text()
pbx = Path('vreader.xcodeproj/project.pbxproj').read_text()
configs = re.findall(r'buildSettings = \{(.*?)\n\s+\};\s+name = (Debug|Release);', pbx, re.S)
for target, bundle in [('vreader','"$(VREADER_APP_BUNDLE_IDENTIFIER)"'),('vreaderTests','com.vreader.tests')]:
    section = spec.split('\n  '+target+':\n',1)[1].split('\n  vreader',1)[0]
    rows = [(block, configuration) for block,configuration in configs
            if 'PRODUCT_BUNDLE_IDENTIFIER = '+bundle+';' in block]
    assert sorted(c for _,c in rows) == ['Debug', 'Release'], target
    for key,value in [('SWIFT_OBJC_INTEROP_MODE','objcxx'),('CLANG_CXX_LANGUAGE_STANDARD','gnu++20')]:
        assert key+': '+value in section, (target,key)
        for block,config in rows:
            assert key+' = '+value+';' in block.replace('"',''), (target,config,key)
    print(target,'Debug and Release interop match the original Hanlin SDK')
PY
# The Python helper joins PROJECT_DIR and the framework path supplied by
# native_artifacts.py. Keep the SDK root relative to the Xcode working dir.
python3 - <<'PY'
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess, os, json
with TemporaryDirectory(prefix="Asufa SDK path ") as tmp:
    project = Path(tmp).resolve()
    sdk = project / 'Vendor/HanlinSDK'
    script = sdk / 'Scripts/SDK/native_artifacts.py'
    script.parent.mkdir(parents=True)
    script.write_text("import json\ndef host_stage(root, operation): print(json.dumps([operation, str(root)]))")
    for name in ('project.yml', 'vreader.xcodeproj/project.pbxproj'):
        line, = (v.strip() for v in Path(name).read_text().splitlines() if 'host-python' in v)
        if name.endswith('pbxproj'):
            line = json.loads(line.split(' = ',1)[1].rstrip(';'))
        args = json.loads(subprocess.check_output(['/bin/sh','-ec',line], cwd=project,
            env=dict(os.environ, SRCROOT=str(project), PROJECT_DIR=str(project))))
        assert args == ['host-python','Vendor/HanlinSDK'], (name, args)
        framework = Path(args[-1]) / 'Vendor/Python/Python.xcframework'
        assert Path(str(project)+'/'+str(framework)) == sdk / 'Vendor/Python/Python.xcframework'
        print(name, 'Python helper receives one project prefix with spaces')
PY
# Run the app-only staging script with a throwaway generated header. The
# SDK's original module-map walk must see imports before the untouched header.
python3 - <<'PY'
import json, os, subprocess, tempfile
from pathlib import Path
with tempfile.TemporaryDirectory(prefix='Asufa metadata ') as tmp:
    project = Path(tmp).resolve()
    sdk = project / 'Vendor/HanlinSDK/Scripts/SDK'
    sdk.mkdir(parents=True)
    (project/'scripts').symlink_to(Path('scripts').resolve())
    headers = project / 'Objects-normal/arm64'
    headers.mkdir(parents=True)
    generated = headers/'vreader-Swift.h'
    generated.write_text('generated')
    (sdk/'native_artifacts.py').write_text("""
from pathlib import Path
import sys, os
assert sys.argv[1:] == ['host-nativescript']
headers=Path(os.environ['PER_VARIANT_OBJECT_FILE_DIR'])/'arm64'
imports, generated=sorted(headers.rglob('*-Swift.h'))
assert generated.read_text() == 'generated'
assert imports.read_text().splitlines() == ['#import <PDFKit/PDFKit.h>', '#import <AuthenticationServices/AuthenticationServices.h>']
""")
    for name in ['project.yml','vreader.xcodeproj/project.pbxproj']:
        line, = (v.strip() for v in Path(name).read_text().splitlines() if 'navon-host-metadata.sh' in v)
        if name.endswith('pbxproj'):
            line = json.loads(line.split(' = ',1)[1].rstrip(';'))
        for arch in ['undefined_arch', 'arm64']:
            subprocess.run(['/bin/sh','-ec',line],cwd=project,check=True,env=dict(os.environ,
                SRCROOT=str(project), PER_VARIANT_OBJECT_FILE_DIR=str(headers.parent),
                CURRENT_ARCH=arch, ARCHS='arm64 x86_64'))
            assert sorted(headers.iterdir()) == [generated] and generated.read_text() == 'generated'
        print(name,'preserves generated Swift header and stages system imports only for metadata')
PY
