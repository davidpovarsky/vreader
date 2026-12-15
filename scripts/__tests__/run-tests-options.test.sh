#!/usr/bin/env bash
# Contract for the environment-controlled xcodebuild options used by focused CI.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN="$HERE/../run-tests.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin"
cat > "$TMP/bin/xcodebuild" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$CAPTURE_ARGS"
printf '%s\n' "${FAKE_SUMMARY-Executed 1 test, with 0 failures}"
echo "${FAKE_RESULT:-** TEST EXECUTE SUCCEEDED **}"
exit "${FAKE_STATUS:-0}"
EOF
chmod +x "$TMP/bin/xcodebuild"

run_fake() {
    env PATH="$TMP/bin:$PATH" \
        DEVELOPER_DIR=/fake/Xcode.app/Contents/Developer \
        TEST_UDID=FAKE-UDID-0000 TIMEOUT_SECS=2 \
        TEST_LOG_PATH="$TMP/xcodebuild.log" \
        CAPTURE_ARGS="$1" \
        "${@:2}" \
        bash "$RUN" Feature177CoreTests
}

assert_arg_pair() {
    local file="$1" first="$2" second="$3"
    if ! awk -v first="$first" -v second="$second" '
        previous == first && $0 == second { found = 1 }
        { previous = $0 }
        END { exit found ? 0 : 1 }
    ' "$file"; then
        echo "missing argument pair: $first $second" >&2
        exit 1
    fi
}

run_fake "$TMP/default.args"
assert_arg_pair "$TMP/default.args" -scheme vreader
assert_arg_pair "$TMP/default.args" -collect-test-diagnostics never

run_fake "$TMP/focused.args" \
    TEST_SCHEME=Feature177Core \
    TEST_COLLECT_DIAGNOSTICS=always \
    TEST_DERIVED_DATA_PATH="$TMP/DerivedData" \
    TEST_CLONED_SOURCE_PACKAGES_DIR_PATH="$TMP/SourcePackages" \
    TEST_RESULT_BUNDLE_PATH="$TMP/result/Feature177.xcresult"
assert_arg_pair "$TMP/focused.args" -scheme Feature177Core
assert_arg_pair "$TMP/focused.args" -collect-test-diagnostics always
assert_arg_pair "$TMP/focused.args" -derivedDataPath "$TMP/DerivedData"
assert_arg_pair "$TMP/focused.args" -clonedSourcePackagesDirPath "$TMP/SourcePackages"
assert_arg_pair "$TMP/focused.args" -resultBundlePath "$TMP/result/Feature177.xcresult"


# Normal Xcode package and macro trust must remain active for every mode.
for captured in "$TMP/default.args" "$TMP/focused.args"; do
    if grep -Eq '^-skip(PackagePlugin|Macro)Validation$' "$captured"; then
        echo "package or macro validation bypass passed to xcodebuild" >&2
        exit 1
    fi
done

# An earlier success line cannot override xcodebuild's final failure status.
if run_fake "$TMP/failed.args" FAKE_STATUS=65; then
    echo "xcodebuild failure reported as success" >&2
    exit 1
fi

# Match the result line itself, not diagnostic output quoting it.
if run_fake "$TMP/diagnostic.args" FAKE_RESULT="note: ** TEST SUCCEEDED **"; then
    echo "quoted diagnostic reported as success" >&2
    exit 1
fi

# A build produces a plan, not a passing test run.
result=$(run_fake "$TMP/build.args" TEST_XCODEBUILD_ACTION=build-for-testing FAKE_RESULT="** TEST BUILD SUCCEEDED **") || exit 1
test "$(printf '%s\n' "$result" | tail -1)" = "RUN-TESTS RESULT: BUILD_ONLY_SUCCEEDED" || exit 1
for action in test test-without-building; do
    if run_fake "$TMP/action.args" TEST_XCODEBUILD_ACTION="$action" FAKE_RESULT="** TEST BUILD SUCCEEDED **"; then
        echo "a build was credited as an executed test" >&2
        exit 1
    fi
done
if run_fake "$TMP/build.args" TEST_XCODEBUILD_ACTION=build-for-testing FAKE_RESULT="** TEST BUILD SUCCEEDED **" FAKE_STATUS=65; then
    echo "failed build credited" >&2
    exit 1
fi
if run_fake "$TMP/build.args" TEST_XCODEBUILD_ACTION=build-for-testing FAKE_RESULT="** TEST EXECUTE SUCCEEDED **"; then
    echo "wrong action marker credited" >&2
    exit 1
fi
# An empty XCTest suite can be followed by a real Swift Testing suite.
for action in test test-without-building; do
    for summary in "" "Executed 0 tests, with 0 failures" "✔ Test run with 0 tests passed after 0.1 seconds."; do
        if run_fake "$TMP/empty.args" TEST_XCODEBUILD_ACTION="$action" FAKE_SUMMARY="$summary"; then
            echo "empty or missing results were credited" >&2
            exit 1
        fi
    done
    run_fake "$TMP/mixed.args" TEST_XCODEBUILD_ACTION="$action" \
        FAKE_SUMMARY=$'Executed 0 tests, with 0 failures\n✔ Test run with 15 tests in 1 suite passed after 1.610 seconds.'
done
echo "run-tests-options: PASS"
