#!/usr/bin/env bash
# Set a job-local Xcode path; never change another build's xcode-select setting.
set -euo pipefail

if [ -z "${DEVELOPER_DIR:-}" ]; then
  XCODE_APP="$(python3 - <<'PY'
from pathlib import Path
apps = sorted(Path('/Applications').glob('Xcode_27*.app'))
if not apps:
    raise SystemExit('No Xcode 27 installation found; do not downgrade the app.')
print(apps[-1])
PY
)"
  export DEVELOPER_DIR="$XCODE_APP/Contents/Developer"
fi
if [ -n "${GITHUB_ENV:-}" ]; then
  echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"
fi
xcodebuild -version
xcrun swift --version
SDK_VERSION="$(xcrun --sdk iphoneos --show-sdk-version)"
case "$SDK_VERSION" in
  27.*) ;;
  *) echo "Expected iOS 27 SDK, found $SDK_VERSION" >&2; exit 1 ;;
esac
if ! command -v xcodegen >/dev/null 2>&1; then
  brew install xcodegen
fi
xcodegen --version
xcodebuild -downloadComponent MetalToolchain
