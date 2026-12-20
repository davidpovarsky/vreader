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
