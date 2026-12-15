#!/usr/bin/env bash
# Purpose: Watchdog wrapper for `xcodebuild test` that PREVENTS the recurring
# ghost/hang failure mode (xcodebuild wedges at 0% CPU with zero output and
# lingers for hours). See .claude/rules/52-test-sim-isolation.md.
#
# Guarantees:
#  - Pins the destination by UDID (TEST_UDID env, else first booted sim).
#  - HARD wall-clock timeout: a wedged run is killed (process tree) after
#    TIMEOUT_SECS (default 900s = 15min) instead of ghosting indefinitely.
#  - Waits on the EXACT pid (rule 49 — identity, not likeness). One job, one
#    owner, one completion channel. The watchdog is cancelled the instant the
#    test finishes first, so it never outlives this invocation.
#  - Emits one unambiguous final line: "RUN-TESTS RESULT: SUCCEEDED|BUILD_ONLY_SUCCEEDED|FAILED|TIMEOUT|NO_BOOTED_SIM".
#
# Usage:
#   scripts/run-tests.sh [only-testing-target]      # default: vreaderTests
#   TIMEOUT_SECS=1200 scripts/run-tests.sh vreaderTests/DebugCommandTests
#   TEST_UDID=<udid>   scripts/run-tests.sh
#   TEST_COLLECT_DIAGNOSTICS=always scripts/run-tests.sh  # opt in when needed
#
# IMPORTANT (rule 52): do NOT drive the SAME simulator (sim-tap / idb / simctl
# openurl eval / verification) while this is running. Sim contention is what
# wedges xcodebuild. Serialize, or point verification at a different UDID.
set -uo pipefail

TIMEOUT_SECS="${TIMEOUT_SECS:-900}"
PROJECT="${TEST_PROJECT:-vreader.xcodeproj}"
SCHEME="${TEST_SCHEME:-vreader}"
CONFIGURATION="${TEST_CONFIGURATION:-Debug}"
XCODEBUILD_ACTION="${TEST_XCODEBUILD_ACTION:-test}"
TEST_ENABLE_TESTABILITY="${TEST_ENABLE_TESTABILITY:-NO}"
TEST_SWIFT_ACTIVE_COMPILATION_CONDITIONS="${TEST_SWIFT_ACTIVE_COMPILATION_CONDITIONS:-}"
ONLY_ACTIVE_ARCH="${TEST_ONLY_ACTIVE_ARCH:-NO}"
COLLECT_DIAGNOSTICS="${TEST_COLLECT_DIAGNOSTICS:-never}"

# Accept one or more -only-testing targets (default: the whole vreaderTests
# suite). Prefer passing the TARGETED suites that cover your change — the full
# suite takes >20 min (rule 52, Cause C).
ONLY_ARGS=()
if [ "$#" -eq 0 ]; then
  ONLY_ARGS=(-only-testing:vreaderTests)
else
  for t in "$@"; do ONLY_ARGS+=(-only-testing:"$t"); done
fi

BUILD_SETTING_ARGS=()
BUILD_SETTING_ARGS+=("ONLY_ACTIVE_ARCH=$ONLY_ACTIVE_ARCH")
if [ "$TEST_ENABLE_TESTABILITY" = "YES" ]; then
  BUILD_SETTING_ARGS+=(ENABLE_TESTABILITY=YES)
fi
if [ -n "$TEST_SWIFT_ACTIVE_COMPILATION_CONDITIONS" ]; then
  BUILD_SETTING_ARGS+=(
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS=$TEST_SWIFT_ACTIVE_COMPILATION_CONDITIONS"
  )
fi

PATH_ARGS=()
if [ -n "${TEST_DERIVED_DATA_PATH:-}" ]; then
  PATH_ARGS+=(-derivedDataPath "$TEST_DERIVED_DATA_PATH")
fi
CLONED_SOURCE_PACKAGES_DIR_PATH="${TEST_CLONED_SOURCE_PACKAGES_DIR_PATH:-}"
if [ -z "$CLONED_SOURCE_PACKAGES_DIR_PATH" ] && [ -d "$PWD/build/SourcePackages" ]; then
  CLONED_SOURCE_PACKAGES_DIR_PATH="$PWD/build/SourcePackages"
fi
if [ -n "$CLONED_SOURCE_PACKAGES_DIR_PATH" ]; then
  PATH_ARGS+=(-clonedSourcePackagesDirPath "$CLONED_SOURCE_PACKAGES_DIR_PATH")
fi
if [ -n "${TEST_RESULT_BUNDLE_PATH:-}" ]; then
  mkdir -p "$(dirname "$TEST_RESULT_BUNDLE_PATH")"
  PATH_ARGS+=(-resultBundlePath "$TEST_RESULT_BUNDLE_PATH")
fi

UDID="${TEST_UDID:-$(xcrun simctl list devices booted 2>/dev/null | grep -Eo '[0-9A-Fa-f-]{36}' | head -1)}"
if [ -z "$UDID" ]; then
  echo "RUN-TESTS RESULT: NO_BOOTED_SIM"
  exit 2
fi

LOG="${TEST_LOG_PATH:-$(mktemp -t run-tests.XXXXXX)}"
mkdir -p "$(dirname "$LOG")"
# The timeout sentinel must not outlive this run (Gate-4 Low: an abnormal
# wrapper exit after the watchdog created it would leak it; a leaked sentinel
# is harmless to LATER runs — the path is per-mktemp — but untidy).
trap 'rm -f "$LOG.timedout"' EXIT
echo "[run-tests] project=$PROJECT scheme=$SCHEME targets=${ONLY_ARGS[*]} configuration=$CONFIGURATION testability=$TEST_ENABLE_TESTABILITY conditions=${TEST_SWIFT_ACTIVE_COMPILATION_CONDITIONS:-default} only_active_arch=$ONLY_ACTIVE_ARCH diagnostics=$COLLECT_DIAGNOSTICS udid=$UDID timeout=${TIMEOUT_SECS}s log=$LOG"

# Reuse one exact built test plan without resolving packages or choosing
# between multiple generated .xctestrun files. The same watchdog still owns it.
CONTAINER_ARGS=(-project "$PROJECT" -scheme "$SCHEME")
if [ -n "${TEST_XCTESTRUN:-}" ]; then
  if [ "$XCODEBUILD_ACTION" != "test-without-building" ] || [ ! -f "$TEST_XCTESTRUN" ]; then
    echo "RUN-TESTS RESULT: INVALID_XCTESTRUN (requires test-without-building and an existing file)"
    exit 2
  fi
  CONTAINER_ARGS=(-xctestrun "$TEST_XCTESTRUN")
fi

ACTIVE_DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"
DEVELOPER_DIR="$ACTIVE_DEVELOPER_DIR" xcodebuild "$XCODEBUILD_ACTION" \
  "${CONTAINER_ARGS[@]}" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS Simulator,id=$UDID" \
  -parallel-testing-enabled NO \
  -collect-test-diagnostics "$COLLECT_DIAGNOSTICS" \
  "${PATH_ARGS[@]}" \
  "${BUILD_SETTING_ARGS[@]}" \
  "${ONLY_ARGS[@]}" >"$LOG" 2>&1 &
pid=$!

# Watchdog: kill the exact test process tree if it exceeds the deadline.
# Tied to THIS pid only — a future xcodebuild run cannot re-arm it (rule 49).
# The host's build daemon is shared. A process-name snapshot cannot prove
# exclusive ownership, so timeout cleanup never stops SWBBuildService.
(
  # Keep the timer a known child so cancelling the watchdog also reaps it.
  sleep "$TIMEOUT_SECS" &
  timer=$!
  trap 'kill "$timer" 2>/dev/null; wait "$timer" 2>/dev/null; exit 0' TERM INT
  wait "$timer" 2>/dev/null || exit 0
  trap - TERM INT
  if kill -0 "$pid" 2>/dev/null; then
    : > "$LOG.timedout"
    echo "[run-tests][watchdog] exceeded ${TIMEOUT_SECS}s — killing owned tree of $pid"
    pkill -9 -P "$pid" 2>/dev/null
    kill -9 "$pid" 2>/dev/null
    echo "[run-tests][watchdog] shared SWBBuildService left running; coordinate any host recovery separately"
  fi
) &
wd=$!

wait "$pid"
rc=$?
if [ -f "$LOG.timedout" ]; then
  # Timeout path: the watchdog is mid-cleanup — let it finish (ms), never
  # interrupt its owned process cleanup.
  wait "$wd" 2>/dev/null
  rm -f "$LOG.timedout"
else
  # Test finished on its own — cancel the watchdog.
  kill "$wd" 2>/dev/null
  wait "$wd" 2>/dev/null
fi

echo "----- last log lines -----"
tail -12 "$LOG"
echo "--------------------------"

# Xcode emits a different terminal marker when it only builds a test plan.
# Never count this as execution, including when using an existing xctestrun.
if [ "$rc" -eq 0 ] && [ "$XCODEBUILD_ACTION" = "build-for-testing" ] &&
    grep -Eq '^\*\* TEST BUILD SUCCEEDED \*\*[[:space:]]*$' "$LOG"; then
  echo "RUN-TESTS RESULT: BUILD_ONLY_SUCCEEDED"
  exit 0
elif [ "$rc" -eq 0 ] && [ "$XCODEBUILD_ACTION" != "build-for-testing" ] && grep -Eq '^(\*\* TEST( EXECUTE)? SUCCEEDED \*\*|TEST( EXECUTE)? SUCCEEDED)[[:space:]]*$' "$LOG"; then
  # Xcode can exit zero for a selector absent from a prebuilt test bundle.
  # Inspect both frameworks: XCTest can be empty before Swift Testing runs.
  if ! grep -Eq '^[[:space:]]*Executed [1-9][0-9]* tests?,|^[[:space:]]*(✔ )?Test run with [1-9][0-9]* tests? (in .* )?passed after ' "$LOG"; then
    echo "RUN-TESTS RESULT: FAILED (no positive test count in Xcode output)"
    exit 1
  fi
  echo "RUN-TESTS RESULT: SUCCEEDED"
  exit 0
elif [ "$rc" -eq 137 ] || [ "$rc" -eq 143 ] || [ "$rc" -eq 9 ]; then
  echo "RUN-TESTS RESULT: TIMEOUT (killed after ${TIMEOUT_SECS}s — sim likely contended; do not drive the sim during tests)"
  exit 3
else
  echo "RUN-TESTS RESULT: FAILED (exit $rc)"
  exit 1
fi
