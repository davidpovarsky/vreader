#!/usr/bin/env bash
# Set a job-local Xcode path; never change another build's xcode-select setting.
set -euo pipefail

if [ -z "${DEVELOPER_DIR:-}" ]; then
  XCODE_CANDIDATES=()
  if ACTIVE_XCODE_PATH="$(xcode-select -p 2>/dev/null)"; then
    XCODE_CANDIDATES+=("$ACTIVE_XCODE_PATH")
  fi
  while IFS= read -r candidate; do
    XCODE_CANDIDATES+=("$candidate")
  done < <(python3 - <<'PY'
from pathlib import Path
for app in sorted(Path('/Applications').glob('Xcode*.app'), reverse=True):
    print(app / 'Contents' / 'Developer')
PY
  )
  for candidate in "${XCODE_CANDIDATES[@]-}"; do
    [ -n "$candidate" ] && [ -d "$candidate" ] || continue
    if CANDIDATE_SDK="$(DEVELOPER_DIR="$candidate" xcrun --sdk iphoneos --show-sdk-version 2>/dev/null)"; then
      case "$CANDIDATE_SDK" in
        27|27.*) DEVELOPER_DIR="$candidate"; break ;;
      esac
    fi
  done
  if [ -z "${DEVELOPER_DIR:-}" ]; then
    echo 'No Xcode installation with an iOS 27 SDK found; do not downgrade the app.' >&2
    exit 1
  fi
fi
# An explicit override is validated too; never fall back silently or change the
# machine-wide xcode-select setting. Export also supports sourcing this script.
export DEVELOPER_DIR
xcodebuild -version
xcrun swift --version
SDK_VERSION="$(xcrun --sdk iphoneos --show-sdk-version)"
case "$SDK_VERSION" in
  27|27.*) ;;
  *) echo "Expected iOS 27 SDK, found $SDK_VERSION" >&2; exit 1 ;;
esac
if [ -n "${GITHUB_ENV:-}" ]; then
  echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"
fi
if ! command -v xcodegen >/dev/null 2>&1; then
  brew install xcodegen
fi
xcodegen --version
xcodebuild -downloadComponent MetalToolchain
