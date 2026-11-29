# Readr interface for VReader

Branch: `chatgpt/readr-interface`. **Component correction in progress.**
The user rejected the previously delivered interface: the Home/reader layout,
source-list navigation and several components did not match the requested
Readr interface. Passing functional tests did not establish visual fidelity.

The corrective implementation follows the actual Readr view structure and
the supplied Home/reader references, while preserving VReader's engines,
data, complete action set and stored settings. The default branch is unchanged.
See [Component reconstruction](COMPONENT_PARITY_2026-11-29.md) for the actual
six-image classification, source-to-component map and explicit version differences.
Fresh runtime comparison, functional gates and a new IPA are required before
this task can be marked complete.

## Historical engineering acceptance — previous interface

The following run and artifacts belong to the previous interface. They remain
valid engineering evidence for their recorded source, **not acceptance of the
corrected component implementation**. They must not be delivered as the new build.

**Completed: 512 selected acceptance cases passed across 13 official result
bundles, with zero failures and zero skips.** The final run finished at
`2026-11-29T03:50:14.726418Z`. Full Debug compilation, complete unsigned
arm64 Release compilation, DEBUG bridge/fixture exclusion and ZIP integrity
all passed. Runner, watchdog and every recorded lane exited 0.

The tested source is `b0e716dc214bda680f6053f7c312896ba7784250`; its application
subtree is `578ad30e414e93834edef96cd359264df8455aa9`. Closeout commits change
documentation only. The independent comparison of all 954 application Swift
files found zero mismatches after reversing only the exact baseline compiler
adapter; the same application subtree is retained at the tested source.

The new `vreader-readr-interface-ios27-unsigned.ipa` is **36,230,879 bytes**,
SHA-256 `2e5c3893dc9da3492d292f7b37b160b616f01589fdbe3601ea238b53f28ede97`.
The verified gallery `VReader-Readr-Interface-2026-11-29.zip` contains
**76 original final20 PNGs** and is **44,117,886 bytes**,
SHA-256 `eaaca6c6cbfadae6784911ad37796f8f8b985adb4c707617d7bb98822d5d0539`.
The gallery/package are delivered separately; image publication to GitHub
was stopped by automatic approval review and no image commit was added.

The IPA is **unsigned** and targets the existing iOS/iPadOS 27 baseline.
It requires the user's signing/install method; no physical-device install
is claimed. Unzip the companion original-screenshot gallery and open
`index.html` to browse the interface offline.

## Design and evidence

- [Design catalog](DESIGN_CATALOG.md): source-backed colors, typography,
  geometry, spacing, components, states and responsive VReader adaptations.
- [Preservation matrix](PRESERVATION_MATRIX.md): full feature/action inventory
  and protected implementation boundaries.
- [Independent source audit](SOURCE_AUDIT_2026-11-29.md): 954-file comparison,
  original actions/bindings, build adapter and explicitly scoped exceptions.
- [Current final acceptance](FINAL_ACCEPTANCE_2026-11-29.json): official
  result bundles, process/gate exits, toolchain and new Release package identity.
- [Validation record](VALIDATION.md): current results and historical failures
  with the precise scope of the runtime evidence.
- [Visual review](VISUAL_REVIEW_2026-11-29.md): capture identities, device
  traits, corrections, exclusions and verified gallery inventory.
- [Controlled window acceptance](WINDOW_ACCEPTANCE_2026-11-29.json): separate
  focused19 evidence for loaded hide/restore and real narrow/minimum/wide states.
- [Historical 511-case matrix](ACCEPTANCE_MATRIX_2026-11-29.json): immutable
  earlier-source record, not added to the final count.
- [Readr attribution](READR_NOTICE.md): pinned source reference and MIT notice.

## Interface and preservation

The library uses warm paper surfaces, ink controls, serif headings, book
jackets, adaptive grids and an additional sidebar in wide iPad windows.
The original source menu, native list swipe actions, collections, tags,
series, HebrewBooks, OPDS and context menus retain their existing routes.
Reader tools, settings, AI and translation use the same design language;
Iris is reserved for AI. All five reading themes and stored font/background
choices remain. There is no data/schema migration.

Native iPad resizing preserves the same book, list/sort selection and
settings routes across wide, intermediate and minimum windows. Local
public UIKit window geometry keeps app controls clear of native window
controls and restores the reader bar below the correct safe area.
Engine/CSS/content offsets remain unchanged, including the small running
chapter divider's existing partial overlap under visible floating chrome.
Hiding chrome exposes that divider.

Runtime verification also exposed a concurrent EPUB cache-publication
failure. Two isolated writes in `ZIPReader.extractEntry` and `extractAll`
now publish completed files atomically. Parser algorithms, cache keys, engine
selection and document bytes remain intact. The production Services exception
and separate DEBUG fixture correction are explicitly documented; deterministic
pre-fix failures and post-fix results are retained.

The reader container has one presentation-only accessibility modifier
while More is visible. The engine stays mounted, all six original rows
remain usable, and native Book details and backdrop dismissal restore
reader interaction. The current phone/iPad cases exercise those routes.

## Reproduce verification and the device build

Use Bash in a fresh isolated checkout of the recorded source on a Mac with
the iOS 27 toolchain. Run the blocks in order and stop on any nonzero exit.
The baseline compiler adapter must be applied once, never again over already
patched files. Temporary compiler changes belong to build evidence, not
the published application source.

```bash
set -e
source scripts/readr-ui-toolchain.sh
mkdir -p build/readr-ui
python3 scripts/ci-preview-compile-patches.py
git diff -- vreader > build/readr-ui/compiler-compatibility.patch
xcodegen generate --spec project.yml
bash scripts/readr-ui-validate.sh
```

The validation script builds the complete Debug app/tests and selects the
40-suite regression gate, eight standard/trait UI cases per device, and
the iPad-only native-window case. It owns fresh simulators and runs serially.
Do not drive its simulators while tests are active. Its 501-case gate, the
separate seven-fixture gate below and the four-format gate form the final 512.

Run the seven existing DEBUG fixture cases separately **once**, after the
validation script finishes and before the format lane. Create and boot a
fresh owned iPhone 17 Pro/iOS 27.2 simulator and wait for boot readiness;
do not reuse a simulator that the validation script has already deleted.
Set `READR_FIXTURE_UDID` to that owned UUID and `READR_FIXTURE_OUTPUT` to a
new evidence directory. The final runner also set Large/light/9:41 and
performed an ordinary built-Debug-app install/launch/terminate preflight.

```bash
: "${READR_FIXTURE_UDID:?Set the fresh owned simulator UUID}"
: "${READR_FIXTURE_OUTPUT:?Set a new fixture evidence directory}"
mkdir -p "$READR_FIXTURE_OUTPUT"
test ! -e "$READR_FIXTURE_OUTPUT/FixtureTests.xcresult"

TEST_UDID="$READR_FIXTURE_UDID" \
TEST_DERIVED_DATA_PATH="$PWD/build/ReadrUIDerivedData" \
TEST_CLONED_SOURCE_PACKAGES_DIR_PATH="$PWD/build/SourcePackages" \
TEST_CONFIGURATION=Debug TEST_ENABLE_TESTABILITY=YES \
TEST_ONLY_ACTIVE_ARCH=YES TEST_XCODEBUILD_ACTION=test-without-building \
TEST_COLLECT_DIAGNOSTICS=never TIMEOUT_SECS=900 \
TEST_LOG_PATH="$READR_FIXTURE_OUTPUT/unit-tests.log" \
TEST_RESULT_BUNDLE_PATH="$READR_FIXTURE_OUTPUT/FixtureTests.xcresult" \
bash scripts/run-tests.sh \
  vreaderTests/TestSeederAZW3FixtureTests \
  vreaderTests/TestSeederMDMultiPageTests

xcrun xcresulttool get test-results summary \
  --path "$READR_FIXTURE_OUTPUT/FixtureTests.xcresult" \
  > "$READR_FIXTURE_OUTPUT/test-summary.json"

python3 - "$READR_FIXTURE_OUTPUT/test-summary.json" <<'PY'
import json, sys
from pathlib import Path
summary = json.loads(Path(sys.argv[1]).read_text())
expected = {"passedTests": 7, "failedTests": 0,
            "skippedTests": 0, "totalTestCount": 7}
actual = {key: summary.get(key) for key in expected}
if actual != expected:
    raise SystemExit(f"Fixture acceptance failed: {actual}")
print("Fixture acceptance: 7 passed, 0 failed, 0 skipped")
PY
```

The explicit environment reuses the completed Debug build and avoids
`run-tests.sh` defaults of `test` and disabled testability. A successful
wrapper exit alone does not establish the selected count. Preserve the
official summary and results before shutting down/deleting only this owned
fixture simulator. These are four AZW3 fixture-lifecycle cases and three
Markdown fixture cases; other TestSeeder suites are not included.

Then run the four actual-file cases and complete device Release build:

```bash
bash scripts/readr-ui-formats.sh
bash scripts/readr-ui-ipa.sh
```

The IPA script builds the full physical-device Release target, verifies
DEBUG bridge/fixture exclusion, checks ZIP integrity and records SHA-256.
Exact completed counts, source, toolchain, timestamps and artifact hashes
are in the validation and final machine-readable records.

## Boundaries of verification

These are selected acceptance cases, not every repository test. AI presentation
uses the existing deterministic DEBUG provider through real UI/coordinator/
render paths. Live AI/MCP/WebDAV backends, local MLX inference, Hebrew OCR
recognition, manual VoiceOver traversal and physical-device installation
were not established by simulator checks. Actual window resizing covers
the recorded geometries, not every narrow RTL or iPad-window combination.
The native Kindle fixture contains MOBI data, not a separate KF8 sample.
Format cases allow bounded settling attempts; the separately recorded cold
EPUB check carries the specific absent-cache/no-retry evidence.
