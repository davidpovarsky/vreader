#!/usr/bin/env bash
# Serial simulator ownership: tests finish before screenshot export or another
# lane starts. Only fresh simulators created by this script are shut down/deleted.
set -euo pipefail

RUN_TAG="${GITHUB_RUN_ID:-local-$(date -u +%Y%m%dT%H%M%SZ)}-${GITHUB_RUN_ATTEMPT:-1}"
OUTPUT="${READR_UI_OUTPUT_DIR:-$PWD/build/readr-ui/$RUN_TAG}"
DERIVED="$PWD/build/ReadrUIDerivedData"
mkdir -p "$OUTPUT"
git rev-parse HEAD > "$OUTPUT/commit.txt"
xcodebuild -version > "$OUTPUT/toolchain.txt"
xcrun simctl list runtimes -j > "$OUTPUT/runtimes.json"
xcrun simctl list devicetypes -j > "$OUTPUT/device-types.json"
CREATED_SIMS=()
cleanup() {
  for udid in "${CREATED_SIMS[@]-}"; do
    [ -n "$udid" ] || continue
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl delete "$udid" >/dev/null 2>&1 || true
  done
}
trap cleanup EXIT

RUNTIME_ID="$(python3 - "$OUTPUT/runtimes.json" <<'PY'
import json, sys
runtimes = json.load(open(sys.argv[1]))['runtimes']
matches = [r for r in runtimes if r.get('isAvailable') and r.get('name', '').startswith('iOS 27')]
if not matches:
    raise SystemExit('No iOS 27 simulator runtime; verification cannot be skipped.')
print(sorted(matches, key=lambda r: tuple(map(int, r['version'].split('.'))))[-1]['identifier'])
PY
)"

UNIT_SUITES=(
  LibraryContainerModelTests LibraryContainerCompositionTests
  LibraryShellTokensTests BookCardViewVisualTests BookRowViewVisualTests
  AIChatViewContrastTests SettingsSectionHeaderTests SettingsIconRowTests
  SheetReSkinSnapshotTests TOCSheetTests ReaderSettingsPanelContrastTests
  ReaderChromeButtonContractTests ReaderBottomChromeTests ReaderMoreMenuRowTests
  ReaderMoreMenuBilingualTests ReaderMoreMenuTranslationSettingsTests
  ReaderMorePopoverTTSGateTests SearchViewReskinTests SearchResultsGroupedListTests
  HighlightActionCardViewTests BookDetailsRouteTests BookDetailsActionsTests
  BookDetailsReadingTimeTests
  ReaderSettingsStoreTests PerBookSettingsTests
  SettingsViewStatsHandoffTests AISettingsViewModelTests
  TXTTextExtractorTests MDTextExtractorTests PDFReaderViewModelLocatorTests
  ZIPReaderTests EPUBParserURLPrefixTests
  ReadiumEPUBNavigationMappingTests ReaderAICoordinatorChatContextTests
  AIReadingBoundaryPolicyTests AINavigationToolsTests
  AIAnnotationMutationToolsTests SemanticRobustnessTests
  MCPOAuthHostIsolationTests AIExactSessionConfirmationIsolationTests
)
UNIT_TARGETS=()
BUILD_TARGETS=(-only-testing:vreaderUITests/ReadrInterfaceSmokeTests
  -only-testing:vreaderUITests/ReadrInterfaceStructureTests
  -only-testing:vreaderUITests/ReadrInterfaceNotesTests
  -only-testing:vreaderUITests/ReadrInterfacePanelTests
  -only-testing:vreaderUITests/ReadrInterfaceWindowTests)
for suite in "${UNIT_SUITES[@]}"; do
  UNIT_TARGETS+=("vreaderTests/$suite")
  BUILD_TARGETS+=("-only-testing:vreaderTests/$suite")
done

export TEST_DERIVED_DATA_PATH="$DERIVED"
export TEST_CLONED_SOURCE_PACKAGES_DIR_PATH="$PWD/build/SourcePackages"
export TEST_CONFIGURATION=Debug TEST_ENABLE_TESTABILITY=YES TEST_ONLY_ACTIVE_ARCH=YES
export TEST_XCODEBUILD_ACTION=test-without-building TEST_COLLECT_DIAGNOSTICS=never

for FAMILY in iphone ipad; do
  LANE="$OUTPUT/$FAMILY"
  mkdir -p "$LANE"
  TYPE_ID="$(python3 - "$OUTPUT/device-types.json" "$FAMILY" <<'PY'
import json, sys
types = json.load(open(sys.argv[1]))['devicetypes']
family = sys.argv[2]
prefix = 'iPhone' if family == 'iphone' else 'iPad'
matches = [d for d in types if d['name'].startswith(prefix)]
preferred = ([d for d in matches if d['name'] == 'iPhone 17 Pro'] if family == 'iphone'
             else [d for d in matches if 'Air' in d['name'] and '11' in d['name'] and 'M3' in d['name']])
if not matches:
    raise SystemExit(f'No {prefix} simulator device type available')
print((preferred or matches)[-1]['identifier'])
PY
)"
  UDID="$(xcrun simctl create "ReadrUI-${GITHUB_RUN_ID:-local}-$FAMILY" "$TYPE_ID" "$RUNTIME_ID")"
  CREATED_SIMS+=("$UDID")
  printf 'udid=%s\ntype=%s\nruntime=%s\n' "$UDID" "$TYPE_ID" "$RUNTIME_ID" > "$LANE/device.txt"
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b
  xcrun simctl status_bar "$UDID" override --time '9:41' --batteryState charged --batteryLevel 100
  export TEST_UDID="$UDID"

  if [ "$FAMILY" = iphone ]; then
    xcodebuild build-for-testing \
      -project vreader.xcodeproj -scheme vreader -configuration Debug \
      -destination "platform=iOS Simulator,id=$UDID" \
      -derivedDataPath "$DERIVED" \
      -clonedSourcePackagesDirPath "$PWD/build/SourcePackages" \
      -skipPackagePluginValidation -skipMacroValidation \
      -parallel-testing-enabled NO \
      "${BUILD_TARGETS[@]}" \
      ENABLE_TESTABILITY=YES ONLY_ACTIVE_ARCH=YES \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
      CODE_SIGN_IDENTITY='' DEVELOPMENT_TEAM='' \
      2>&1 | tee "$OUTPUT/simulator-build.log"
    TIMEOUT_SECS=900 TEST_LOG_PATH="$LANE/unit-tests.log" \
      TEST_RESULT_BUNDLE_PATH="$LANE/UnitTests.xcresult" \
      bash scripts/run-tests.sh "${UNIT_TARGETS[@]}"
  fi

  # Preserve eight action/trait cases; add two each for structure, Notes and handoff.
  # Change only our simulator's content-size category BETWEEN test invocations.
  LANE_RESULT=0
  for GROUP in standard structure notes panels hebrew accessibility; do
    GROUP_OUTPUT="$LANE/$GROUP"
    mkdir -p "$GROUP_OUTPUT"
    case "$GROUP" in
      standard)
        SIZE=large
        UI_CLASS=ReadrInterfaceSmokeTests
        METHODS=(testLibraryLightKeepsSearchSortingSourcesAndActions
          testEmptyLibraryRetainsImport testDarkLibraryListPreservesBookContextMenu
          testSettingsRetainsStorageReadingAndAIEntries
          testEPUBReaderRetainsAllChromeAndSheetRoutes testChatPresentationWithExistingDebugProvider)
        ;;
      structure)
        SIZE=large
        UI_CLASS=ReadrInterfaceStructureTests
        METHODS=(testHomeUsesSeparateHorizontalReadingShelves
          testReaderUsesNativeGroupsSlimFooterAndRetainedSidebar)
        ;;
      notes)
        SIZE=large
        UI_CLASS=ReadrInterfaceNotesTests
        METHODS=(testGlobalNotesEditingClearingExportAndLocatorPreserveRecords
          testGlobalNotesRemovalPreservesTheBookAndOtherRecord)
        ;;
      panels)
        SIZE=large
        UI_CLASS=ReadrInterfacePanelTests
        METHODS=(testTXTEmptyContentsHandsOffToRealSearchAndRetainsReader
          testEPUBFilteredContentsHandsOffToSearchAndNavigatesRealResult)
        ;;
      hebrew)
        SIZE=extra-extra-extra-large
        UI_CLASS=ReadrInterfaceSmokeTests
        METHODS=(testHebrewLargeTypeAndLandscapeKeepsControlsReachable)
        ;;
      accessibility)
        SIZE=accessibility-extra-extra-extra-large
        UI_CLASS=ReadrInterfaceSmokeTests
        METHODS=(testAccessibilityTypeKeepsEveryLibraryToolbarActionReachable)
        ;;
    esac
    xcrun simctl ui "$UDID" content_size "$SIZE"
    xcrun simctl ui "$UDID" content_size > "$GROUP_OUTPUT/content-size.txt"
    grep -Fxq "$SIZE" "$GROUP_OUTPUT/content-size.txt"
    UI_TARGETS=()
    for METHOD in "${METHODS[@]}"; do
      UI_TARGETS+=("vreaderUITests/$UI_CLASS/$METHOD")
    done
    UI_RESULT="$GROUP_OUTPUT/InterfaceTests.xcresult"
    GROUP_STARTED_EPOCH="$(date +%s)"
    set +e
    TIMEOUT_SECS=1200 TEST_LOG_PATH="$GROUP_OUTPUT/interface-tests.log" \
      TEST_RESULT_BUNDLE_PATH="$UI_RESULT" \
      bash scripts/run-tests.sh "${UI_TARGETS[@]}"
    RESULT=$?
    set -e
    if [ -d "$UI_RESULT" ]; then
      xcrun xcresulttool export attachments --path "$UI_RESULT" --output-path "$GROUP_OUTPUT/screenshots" || true
      xcrun xcresulttool get test-results summary --path "$UI_RESULT" > "$GROUP_OUTPUT/test-summary.json" || true
    fi
    if [ "$RESULT" -ne 0 ]; then LANE_RESULT="$RESULT"; fi
    if ! grep -Eq "Test Suite '$UI_CLASS' passed" "$GROUP_OUTPUT/interface-tests.log"; then
      echo "Interface group $GROUP did not execute; refusing a zero-test green." >&2
      LANE_RESULT=1
    fi
    if ! python3 - "$GROUP_OUTPUT/test-summary.json" "${#METHODS[@]}" <<'PY'
import json, sys
result = json.load(open(sys.argv[1]))
expected = int(sys.argv[2])
actual = tuple(result[k] for k in ('totalTestCount', 'passedTests', 'failedTests', 'skippedTests'))
if actual != (expected, expected, 0, 0):
    raise SystemExit(f'Expected all {expected} selected cases to pass without skips; got {actual}')
PY
    then
      LANE_RESULT=1
    fi
    if [ "$GROUP" = panels ] && [ "$RESULT" -eq 0 ]; then
      if ! python3 scripts/readr-ui-verify-txt-rendered-content.py \
        "$UDID" "$GROUP_OUTPUT" "$GROUP_STARTED_EPOCH" "$GROUP_OUTPUT/screenshots"; then
        LANE_RESULT=1
      fi
    fi
    if [ "$GROUP" = notes ] && [ "$RESULT" -eq 0 ]; then
      if ! python3 scripts/readr-ui-verify-annotation-export.py \
        "$UDID" "$GROUP_OUTPUT" "$GROUP_STARTED_EPOCH"; then
        LANE_RESULT=1
      fi
    fi
  done
  xcrun simctl ui "$UDID" content_size large
  if [ "$FAMILY" = ipad ]; then
    # Cross the actual window-width breakpoint in one landscape app session.
    WINDOW_OUTPUT="$LANE/window"
    mkdir -p "$WINDOW_OUTPUT"
    xcrun simctl ui "$UDID" content_size > "$WINDOW_OUTPUT/content-size.txt"
    grep -Fxq large "$WINDOW_OUTPUT/content-size.txt"
    WINDOW_RESULT="$WINDOW_OUTPUT/WindowTests.xcresult"
    set +e
    TIMEOUT_SECS=1200 TEST_LOG_PATH="$WINDOW_OUTPUT/window-tests.log" \
      TEST_RESULT_BUNDLE_PATH="$WINDOW_RESULT" \
      bash scripts/run-tests.sh \
        vreaderUITests/ReadrInterfaceWindowTests/testNativeNarrowWindowRetainsLibraryReaderSettingsAndState
    RESULT=$?
    set -e
    if [ -d "$WINDOW_RESULT" ]; then
      xcrun xcresulttool export attachments --path "$WINDOW_RESULT" --output-path "$WINDOW_OUTPUT/screenshots" || true
      xcrun xcresulttool get test-results summary --path "$WINDOW_RESULT" > "$WINDOW_OUTPUT/test-summary.json" || true
    fi
    if [ "$RESULT" -ne 0 ]; then LANE_RESULT="$RESULT"; fi
    if ! grep -Eq "Test Suite 'ReadrInterfaceWindowTests' passed" "$WINDOW_OUTPUT/window-tests.log" ||
       ! grep -Eq "Test Case .*ReadrInterfaceWindowTests testNativeNarrowWindowRetainsLibraryReaderSettingsAndState.* passed" "$WINDOW_OUTPUT/window-tests.log"; then
      echo "Native iPad window case did not pass; refusing a zero-test green." >&2
      LANE_RESULT=1
    fi
  fi
  if [ "$LANE_RESULT" -ne 0 ]; then exit "$LANE_RESULT"; fi
  xcrun simctl shutdown "$UDID"
done

echo 'READR-UI RESULT: SUCCEEDED (iPhone + iPad, real app tests and screenshot attachments)'
