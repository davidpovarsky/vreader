# Readr interface — validation record

Updated: 2026-11-29 (Asia/Hebron).
Baseline: `64bff5b4251c303b7718cbd4f025bf949a64070a` on `chatgpt/original-ui-ios26`.
Initial interface snapshot: `cd6fad74d53b5de627e937c007b8d2370335d275`.
Complete interface snapshot: `86c4f4d6abf61200fb559e9296c58b8a256241dc`.
Complete-interface snapshot tree: `67fe29b40667a37e2f5853db68d4d55eebf82f54`.

## Current acceptance record

The complete interface, presentation corrections, dependency lock and generated
Xcode project are published on `chatgpt/readr-interface`. The app/test revision
for the original final15 matrix is
`666ee77be0bace35842e2fb3e0b9e62f3d4eefde`, tree
`b395b5a38174330004623d244f2ee5d0ef85162f`. Its app-fix parent
`0b10515f7c201c3f83043b734ca7acb0da5487df` adds exactly one accessibility
modifier to the existing reader-content Group while More is visible. The
test-only child preserves every original assertion and adds durable restoration
checks. Later documentation commits do not change these application/test bytes.

**Completed original matrix: 2026-11-29T00:59:04.345606Z to
2026-11-29T01:35:36.560904Z.** The final15 runner and watchdog both exited 0.
All **511 executed cases passed, with zero failures and zero skips**:
484 cases in the selected 40-suite unit regression gate, seven fixture cases,
eight iPhone interface cases, eight iPad interface cases, and four real-file
format cases. The complete unsigned arm64 Release build, DebugBridge/fixture
exclusion gate and packaged ZIP integrity check also passed.

The immutable [machine-readable matrix record](ACCEPTANCE_MATRIX_2026-11-29.json)
contains all 14 official result-bundle summaries, source/toolchain identities,
actual device traits, gate exits, dependency-lock verification and 111 payload
paths. Its own overall-task field remains pending because it records the state
before the separately planned genuine iPad window/reader-overlay supplement.
Do not rewrite that historical record or add exploratory probe cases to 511.

Overall interface acceptance still requires that focused supplement, completion
of visual review and artifact handoff. The eight full-screen iPad cases do not
themselves establish Split View or Stage Manager behavior. The supplemental
check must measure an actual app-window width change in the same orientation
and session, exercise the narrow layout, and restore the wide sidebar.
Simulator canvas zoom or an injected size-class override is not equivalent
evidence. The initial control/overlay survey is diagnostic, not resize acceptance.

| Gate | Observed result | Evidence and scope |
| --- | --- | --- |
| Complete Debug app and test build | **Passed on 666ee77b** | Full app, all production dependencies and strengthened durable UI tests |
| Final selected unit regressions | **484/484 passed across 40 suites** | 481 Swift Testing cases in 39 suites plus three XCTest cases; zero failures/skips |
| Final DEBUG fixture regressions | **7/7 passed** | Existing fixture lifecycle cases, zero failures/skips |
| Final iPhone interface | **8/8 passed** | EPUB sheets, all six exact-ID More rows, native Book details and both dismissal/restoration paths; actual-Dark mock chat; library/settings routes; Hebrew/XXXL portrait/landscape and genuine system AX5 |
| Final iPad interface | **8/8 passed** | Same complete cases on a fresh iPad Air 11-inch M3/iPadOS 27.2; full-screen portrait/landscape and actual system traits |
| Final real-file formats | **4/4 passed** | Committed TXT, Markdown, PDF and native Kindle-route fixtures imported and rendered with shared chrome and Back to Library |
| Genuine iPad window resize | Pending focused supplement | Actual width crossing the sidebar's 900 pt boundary; native controls, reader/settings routes and measured window geometry |
| Reader overlay observation | Source comparison supports preserved behavior; runtime companion pending | Baseline 36 + 12 pt and current 44 + 4 pt toolbar both occupy 48 pt under the same safe-area filler; existing engine/CSS/scroll blobs are unchanged |
| Focused EPUB cache regressions | **Both deterministic RED→GREEN contracts established; 29/29 passed** | Held-reader tests prove both active atomic writers; these overlap later suites and are not added to 511 |
| Genuine cold EPUB first open | **Passed on e9cd2441; cache code unchanged afterward** | Cold11: cache count 0 before first open, no retry, clean first settle 00:20:36Z |
| Focused More correction | **14b and both final15 device cases passed** | Exact app bytes published; no node-removal or manual VoiceOver claim |
| Visual review | In progress; 57 current-source originals accepted | Two iPad EPUB/More frames await the overlay companion; tutorial-obscured phone Search excluded, clean iPad Search accepted |
| Physical-device Release and exclusion gate | **Passed** | Complete arm64 target and DebugBridge/fixture exclusion both exit 0 |
| Unsigned IPA identity and integrity | **Passed** | Actual built identity, architecture, ZIP integrity, 111 payload entries, size and SHA-256 inspected |
| Artifact handoff | In progress | IPA and safe matrix JSON staged on Windows and size/SHA matched against Mac; final links/gallery follow the supplemental gate |

### Inspected Release artifact

| Field | Observed value |
| --- | --- |
| Filename | `vreader-readr-interface-ios27-unsigned.ipa` |
| Bytes | `36217378` |
| SHA-256 | `0f42c4bd8a1ed13ad328ab7eb888933316e3297e38ea1120b750fa8bab229286` |
| Bundle identifier | `com.vreader.app` |
| Version/build | `3.67.7 (1049)` |
| Minimum OS | `27.0` |
| Architecture/device families | `arm64`; iPhone and iPad |
| Device SDK/toolchain | `iphoneos27.0`; Xcode 27.0 / 27A266a |
| Signing | Unsigned; `CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO` |
| Payload/ZIP | 111 entries; integrity check passed |
| Package lock | All 30 unique pins and 8 direct dependency declarations retained; published, working, pre-build and Release lock bytes identical |
| Lock SHA-256 | `2fcd5cc0c0fb524884f34196c6dad3b11feefd772ebe0819cf3b248edb46a7f0` |

The inspected package is staged at
`C:\ProgramData\SentinelX\uploads\vreader-readr-delivery-20261129\artifacts\vreader-readr-interface-ios27-unsigned.ipa`.
Its companion immutable matrix record is
`acceptance-summary-matrix-511.json`, 29,439 bytes, SHA-256
`12bb9510621065a6c62489efa74ef5f478e6e8949c55448e2dbe36277da3857d`.
Both transfer checks matched their Mac originals. No physical-device
installation or signing success is implied.

The four-format script imports backing files from committed deterministic
fixtures and permits up to three settle attempts. The native Kindle case uses
a `mini-azw3` fixture containing MOBI data; it is not a claim to have tested a
separate KF8 sample. These results are not broad user-library coverage or
generalized retry-free cold-open proof. The independently recorded cold11 EPUB
result carries that specific absent-cache/no-retry evidence.

All original final15 results remain bound to 666ee77b even if a later test-only
supplement is published. The application-source digest remains
`62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0`.
The selected matrix uses a deterministic DEBUG AI provider through the real UI
composer/coordinator/render path. Live external accounts/services, local model
inference, manual VoiceOver traversal and physical-device installation are
separate from this evidence.

Historical results remain separate: the original 38 regression suites
passed 468/468 in completions 03 and 04, seven fixture tests passed in
completion 03, and six earlier library/settings/trait cases passed. Final15
reran every required full-screen UI case on the current application.

### Cold EPUB investigation and test-transition corrections

The first new-regression build at b2c7c51f failed before test execution:
Swift Testing’s `#require` expression closure needs its own throwing call
handling. Test-only 98dff323 evaluates the two FileHandle reads before passing
the optional values to `#require`; every overlap assertion is unchanged.
The original build exit 65/log is retained separately from the RED rerun.
The enduring validation script now selects 40 suites, adding ZIPReader and the
cold-parser integration suite while retaining all original 38.

Run 05 compiled successfully but its two targeted phone cases stopped during
sheet/chrome transitions before the final More and chat checks. The test-only
70da23bc checkpoint uses the observed native Sheet Grabber to dismiss Annotations,
retains Export and disappearance assertions, and preserves all 55 Smoke plus 11
Support assertions with four additional checks. The b2c7c51f helper further
separates shared chrome visibility (Back) from document readiness (Contents):
Back must be hittable within 8 seconds and Contents within the existing 25-second
book-load budget. This helper correction does not repair an EPUB parse failure.

Run 06 compiled but both phone cases exposed an actual cold EPUB error. In
isolated diagnostic 07 the valid 2,198-byte fixture and its imported copy shared
SHA-256 `f284fd074ccd1d3c1a78985464d9e1be27975f4029f3c2ddef8428ca10684af4`.
The completed container.xml and OPF were valid and had expected hashes. An
ordinary no-seed relaunch and reopen of the same file succeeded with unchanged
bytes and nanosecond modification time, without cache modification. That warm
reopen is diagnostic evidence only, not a substitute for first-open acceptance.

Independent source review identified separate reader and eager-TOC parser
instances using the same cache. The original `ZIPReader.extractEntry` wrote
in place. At `98dff323` the complete Debug test build passed and 15 tests ran:
14 passed, 1 failed, 0 skipped. The failure was the exact deterministic
`extractingEntryDoesNotTearAnExistingRead` assertion, with 4,096-byte mixed
content instead of the complete original. The eight-parser integration passed
that run and is not claimed as the negative proof. Evidence is retained under
`epub-atomic-regression-20261129-08/red-02/Regression.xcresult`, with the
actual runner exit 1 and separate summary/log.

Commit `71af273d` changes only the write call to `options: .atomic`. The new
954-file digest and one Services correctness exception are explicit below.
The five-suite GREEN run passed 28/28 with zero failures/skips and successful
build/runner exits: ZIPReader 8, URL-prefix/cold-parser 7, Nav/TOC 4, Cover 2 and
PreExtractor 7. A fresh-device check at `cold-epub-fixed-20261129-09` then found
zero matching cache directories before the first open, settled without error
or retry, and rendered the complete expected EPUB body and reader chrome.
The original PNG has 314,188 bytes and SHA-256
`67c4da902401e9de5a356436318b158b4019d8752d7d4db7aff60cbb74e40418`.
No warm-cache workaround or automatic retry was added to hide the failure.

A subsequent source review found another actual production writer:
BookImporter persists the book, posts `.bookDidImport`, then launches an
unawaited `EPUBPreExtractor.preExtract` task that calls `extractAll`. Metadata
extraction only reads ZIP entries in memory and does not warm that cache.
Consequently a newly visible book can be opened while bulk extraction writes
in place. Test-only `1e1cbe933` adds a separate deterministic held-reader test
for real `extractAll`, retaining the original `extractEntry` test’s assertions
through a shared helper. Its cold integration also starts real pre-extraction
as a ninth task beside the eight parsers and joins all children before cleanup.
The pre-extractor may legitimately skip work if a parser publishes its sentinel
first; only the held-reader bulk test provides deterministic negative proof.
Bulk RED at `1e1cbe933` then compiled and ran 16 tests: 15 passed, 1 failed, 0 skipped.
Only `extractingAllDoesNotTearAnExistingRead` failed at its mixed-byte assertion;
the corrected single-entry test and all seven URL-prefix/integration cases
passed. Evidence is retained in
`epub-bulk-atomic-regression-20261129-10/red/Regression.xcresult` and its
per-suite summary. Commit e9cd2441 adds only the second atomic write option,
inside extractAll. The five-suite GREEN check passed 29/29 with zero failures
or skips: ZIP 9, URLPrefix 7, NavTOC 4, Cover 2 and PreExtractor 7. Fresh cold-open11
on e9cd2441 then passed without retry after confirming zero matching caches;
first settle was 2026-11-29T00:20:36Z and the cached XML matched expected bytes.
The new PNG is byte-identical to the independently reviewed 71af frame, with
its distinct fresh source/run provenance recorded in the visual report.
The final interface run and its test-only continuation use the same app source.
`extractEntries(matching:)` has no app/test caller and remains outside this fix.

Diagnostic 07 was launched with the existing DEBUG `--force-dark` root override
while the reader used Paper. Its white status-bar treatment therefore does not
establish a new production regression: the root override, reader preference
and theme mapping files are byte-identical to the original baseline, and the
root test modifier is absent from Release. The genuine cold-open frames at
`71af273d` and `e9cd2441` omit that override and confirm black status-bar
time/Wi-Fi against Paper under system dark appearance. This required no
production status-bar or theme change.

### Corrections established by runtime and visual evidence

The unit reruns confirm the corrected contrast, search and deterministic
reading-time concurrency checks. The first corrected unit attempt had 467
passes and one fixed-delay reading-time failure. Its replacement controls
request completion order explicitly and retains every original stale-result
rejection assertion; no application behavior changed to make the test pass.
The seven existing fixture regressions passed after the DEBUG-only seeder
correction.

The first phone chat attempt encountered an XCTest launch-process-ID failure
under severe Mac load. The subsequent bd600f7a mock-chat run passed. The first
EPUB case assumed every sheet had Close; Annotations intentionally retains
Export and native sheet dismissal. Its corrected test checks that actual
contract, keeps exact Close identifiers for TOC/Display, and verifies return to
the reader. Those portions passed in the next two EPUB runs.

The More menu then exposed an actual accessibility-identifier propagation
problem: all six buttons inherited the container ID. The ff5dcc application
correction adds explicit containment to the root menu and conditional bilingual
cluster. The 3715796e test requires exact IDs, uniqueness and hittability.
The 04 result restores the original row IDs but still reports the first row
unhittable; its original screenshot shows all six rows fully visible. The
2e51c462 correction declares the existing transient menu modal to accessibility
and supplies Escape through its unchanged `onClose` callback. That correction alone did not
resolve the hit-point inconsistency; the verified additional presentation
correction is recorded below.

A separate bounded diagnostic on the frozen 3715796e app found one enabled
element per row identifier, each at the visible expected frame but reporting
`isHittable == false`. A synthesized center tap **did open Book details**:
the after-tap accessibility tree contains its actual title, metadata and
actions. The diagnostic's initial negative destination boolean used the wrong
element type (`Other` instead of the observed `ScrollView`) and is not evidence
of a lost action. The e6662670 acceptance test retains all strict hittability
checks, taps the exact Book details identifier without a coordinate fallback,
and requires the real `bookDetailsSheet` scroll view. The temporary diagnostic
test was removed before the acceptance build.

In completion09, the EPUB case reached the visible More menu but failed at
SmokeTests line 152: `app.otherElements["readerMorePopover"]`. The exported
accessibility tree identifies the modal as an `Alert`, with all six action
identifiers present once. Test-only `21f38336` therefore uses the exact Alert
identifier, preserves its five-second existence requirement and adds a
unique-container assertion. All row identifiers, conditional translation
rows, individual hittability/count requirements, the exact Book details tap
and the eight-second ScrollView destination check are unchanged. Independent
review passed; the subsequent completion12 failure and final15 success are
recorded below.

Visual review found that the medium-height chat sheet's fixed 60-point spacer
pushed empty-state guidance below the visible message area. The 2e51c462 change
uses a compact leading symbol/text row with the same guidance, dynamic headline
and wrapping. The original composer, callbacks and conversation state remain.
The augmented chat test selects the existing **Dark** reader theme explicitly,
asserts its selection, and requires visible guidance before sending a message.
That exact case passed on e9cd2441 in 62.4 seconds during completion09. All
three original frames were hash-verified and independently reviewed: actual
Dark selection, complete compact guidance in the medium-height sheet, and
the mock response with composer above the keyboard. This is a successful
case within a one-pass/one-failure group, not a passing result for that group
or proof of a configured live AI backend.

### Verified More correction and complete EPUB acceptance

Completion12 passed the native Alert query and uniqueness assertion but
failed strict `readerMoreReadAloud` hittability at SmokeTests line 163.
The case ran for 97.748 seconds; its 110.4-second bundle reported zero
passed, one failed and zero skipped. Runner and watchdog both exited 1.
Loading, chrome, Contents, Annotations dismissal, Display and Search had passed.

All six identifiers appeared once at visible frames. A full-frame backdrop
preceded them inside the Alert; the EPUB WebView followed as a sibling.
The original PNG was 754,956 bytes, SHA-256
`12f44585b1f302f26054a3597a31b14606bc932854647fb41070e93ed2f9f8f9`,
identical to earlier visible-menu diagnostics. Visual inspection did not
establish hittability or a physical touch obstruction.

Temporary diagnostic13 had a test-only CGRect-formatter compile failure;
its cleanup restored the published test. Diagnostic13b compiled with
`String(describing:)`. It recorded all six unique, enabled buttons as
nonhittable; the Alert and backdrop were also nonhittable, while the EPUB
reader was hittable. Nevertheless, the native exact-ID Book details tap
opened the actual ScrollView despite a logged `{-1, -1}` hit point.
That diagnostic passed and restored the original test bytes; it was not
strict acceptance.

The one-factor app probe added only
`.accessibilityHidden(showMorePopover && isChromeVisible)` after the existing
engine-content Group. All six rows, the Alert and backdrop became hittable;
the reader became nonhittable. Probe14 stopped on a new diagnostic assumption
that the native reader container should cease to exist. Its normalized
debug tree remained identical: 104 lines, including the 29-line EPUB subtree
and nine static texts. Both app and test bytes were restored.

[Apple's exists contract](https://developer.apple.com/documentation/xcuiautomation/xcuielement/exists)
describes membership in the UI hierarchy, including elements hidden or
covered by another element. Independent review therefore approved correcting
only the new diagnostic predicate to require a nonhittable reader while
More is open, followed by restored hittability. Every original six-row
requirement and native action remained unchanged; no node-removal claim is made.

Probe14b passed in 118.678 seconds, zero failures/skips, runner/watchdog exits
0, finishing at 2026-11-29T00:53:21Z. All six rows were unique, enabled and
hittable. Native Book details opened its actual ScrollView; native grabber
dismissal restored reader hittability and chrome. Reopening More and tapping
outside the card dismissed it and restored the reader again. The exact
app-file SHA-256 was
`540af6be7efe670d2d8c0900438aabbaaae0536d809c710cc40f57ebc30c0791`;
those bytes are published at 0b10515f.

The durable tests at 666ee77b retain all 56 original Smoke assertions and
16 original Support assertions, adding nine and seven respectively. They
require a hittable reader before More, bounded waits for its modal state,
all original exact-ID row/action checks, and restoration after both
dismissals. Only the backdrop helper uses a coordinate, derived from actual
row/backdrop frames and guarded inside the backdrop but outside the card.
There is no action-row coordinate fallback or arbitrary minimum side margin.

The complete strengthened EPUB acceptance case subsequently passed 1/1 in
final15 on 666ee77b, with zero failures/skips and nine frozen PNGs. This is
distinct from the earlier diagnostic pass. Fresh actual-Dark chat also
passed 1/1 on the same app; the remaining final gates are still pending.

### Source and evidence identity

All **954 tracked app Swift files** at 0b10515f and test-only 666ee77b produce
`62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0`.
Local/published equality passed at 2026-11-29T00:57:40.537921Z. The independent
normalized Mac comparison at 2026-11-29T00:59:21.251728Z also matched every
file with zero mismatches. Only the eight established CI files differ, each
matching its complete scripted transformation across nine exact patterns.
The bounded read-only check exited 0 and made no source or simulator change.

Current differences from the original baseline are **157 app paths**:
**155 presentation files, one DEBUG fixture-reset file and one ZIPReader
Services exception containing two atomic-write corrections**.
ReaderContainerView's whole-file baseline diff is exactly one accessibility
modifier. Engine selection, construction, lifecycle, gestures and actions
remain unchanged. Models/ViewModels, schema/preferences, all seven routing
contracts and the full project specification remain unchanged. Identifier
occurrences are 456 to 463, with no baseline identifier or named-binding loss.

The app subtree is `fc2df4fe628d2afe19288c0669b582a8ecb6751b`.
The generated project, unchanged iOS27 requirement, app identity/version and
all eight direct dependency declarations are verified separately from the
Swift-file digest. The resolved lock contains the actual 30-package graph.
The build retains every production engine and dependency.

Earlier proofs retain their own identities: e9cd2441 matched
`dcb3b6118e9929d0cda60cde9fc1df5518f315793d683fd16af4747d681bf0b0`
at 00:16:10.680232Z; 71af/1e matched
`68df6b719fdd073d21ab097e1148e0d2d7e6277b5045e3df0a0f37c81e25f4ca`
at 00:02:49.144556Z; e6662670 matched
`c37d42edb159730c3216e0e9993faf676eebcbac718ae00d88a82cb2cee81088`
on 2026-11-28 at 23:27:29.177768Z. Both atomic fixes and the new accessibility
modifier remain in their respective source digests. They are never normalized
away as build compatibility changes.

Evidence remains under
`/Users/m1/builds/vreader-readr-interface-20261127/final-validation`,
outside disposable build products. This includes historical runs, original
failures, both EPUB RED/GREEN sets, true cold opens, More diagnostics and
final15. The first frozen manifest's 1,928 files and SHA-256
`9cf067e867c7bbebcb7efd3404a1ead795bb6b2037ef3ccfadd999fc6665dbd4`
identify a historical checkpoint, not the newest app. Source snapshots,
xcresults, original PNGs, accessibility exports, logs and gate exits remain
separate. Only the validation owner drives a simulator while XCTest is active.

## Environment and historical diagnostic runs

The existing SSH connection to the new Mac was located and successfully used
on 2026-11-27, first through Windows and subsequently through the user's
Oracle host after Windows disconnected. The machine has macOS 27,
Apple Silicon, Xcode 27.0 (27A266a), Swift 6.4 and iOS 27/27.2 simulator
runtimes. XcodeGen 2.48.0 generated the complete project, the Metal toolchain
was installed and full dependency resolution completed successfully.

The complete published snapshot was fetched into an isolated checkout and
its commit/tree verified. The existing eight CI compiler-compatibility patch
groups were applied with their diff retained. Full Debug build-for-testing
and unsigned arm64 iOS 27 Release builds passed at `ceafaf2e043b2a2489bb19f19a5957df0771ddd7`.
The Release DebugBridge/fixture exclusion gate passed. Each lane owns fresh
simulators; unrelated running simulators and projects are left alone.

The tracked dependency lock was stale (nine pins) relative to the unchanged
project specification. Xcode resolved 30 pins; all eight directly declared
versions/revisions match `project.yml`. The resolved lock and generated
Xcode project are now published, with their identities retained in the build
evidence. No dependency declaration was added or changed.

### Observed diagnostic results before the final corrections

| Check | Actual result | Qualification |
|---|---|---|
| 38 selected regression suites | 466 passed, 2 failed, 0 skipped; 468 total | Sepia track contrast and a fixed-delay search test required correction |
| Initial eight iPhone UI cases | 3 passed, 5 failed | Three fixture-bootstrap deadlocks and two Settings Done identifier assumptions |
| Corrected iPhone trait checks | 2/2 passed | Genuine system XXXL Hebrew/landscape and system AX5 |
| iPad diagnostics | 5/5 passed, 0 failures/skips | Library, import, settings/AI routes, genuine XXXL/RTL/landscape and AX5 |
| Real TXT, Markdown, PDF and AZW3 files | 4/4 passed | Imported-file hashes, real rendering, shared chrome and return to the retained library item |
| Full Debug app and test build | Passed | Complete production dependency graph and all test sources |
| Full Release app and exclusion gate | Passed | Preliminary unsigned IPA; rebuild required after corrections |

These diagnostics used the published `ceafaf2` snapshot plus the recorded
test/script corrections. They are not final acceptance for the later fixes.
Eleven actual screenshots were independently reviewed. Genuine Hebrew
landscape and all four reader-format captures passed visual review. The
genuine AX5 Settings profile card exposed a real narrow-column layout defect,
even though its controls were reachable. That visual finding, the unscaled
sort label and duplicate AI-settings chevron are corrected before acceptance.

The Sepia control track measured 1.7846:1 against the existing 1.8:1 threshold.
The presentation adapter now uses ink at 34%, yielding 1.9018:1 for Sepia and
2.0541:1 for Paper, while retaining the model tokens and assertion thresholds.
The asynchronous search test uses the existing bounded `pollUntil` helper
instead of an unconditional 50 ms delay. Fixture reseeding is corrected only
inside the DEBUG harness, as documented in the preservation matrix.

The updated UI lane changes each owned simulator's real system content-size
category between standard/XXXL/AX5 test groups. Full-screen screenshots and an
actual window-rotation wait replace the invalid cropped landscape evidence.
The Settings container is explicitly accessible so it preserves Done's ID.

At the end of this historical diagnostic phase, the corrected 38-suite,
eight-case-per-device, four-format and Release runs had not yet executed.
The current acceptance table above supersedes that checkpoint; these older
diagnostics are not substituted for a later passing run.

The earlier diagnostics were written under the isolated checkout's
`build/readr-ui` and `build/readr-formats` directories. On continuation, the
old `repo/build` directory was absent, including those result bundles and the
preliminary IPA. The observations above are historical records, not currently
deliverable artifacts. Fresh evidence is being regenerated outside that
disposable directory; no old IPA is represented as the final corrected build.

### Earlier access blockers (resolved by the SSH route)

GitHub's [workflow page](https://github.com/davidpovarsky/vreader/actions/workflows/build-unsigned-ipa.yml)
reports that Actions has been disabled on this fork because of usage volume;
a repository maintainer can re-enable it. The initial interface snapshot has
no workflow run and no check run. The available cloud browser is signed out.

The new Mac server was initially absent from the connected host inventories. A
single targeted, noninteractive SSH check to the previously authorized Mac
timed out on port 22. No credentials, host keys or host access controls were
changed. This historical Mac has not been identified as the new build server.

The working environment later disconnected during publication and returned
with all 154 audited app files intact. The complete snapshot was published
directly to GitHub in bounded batches; the resulting tree matches the audited
local tree exactly. Earlier builds of the base branch do not validate this UI.

## Completed checks

| Check | Evidence / meaning |
|---|---|
| Readr source study | Pinned source `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`, actual design/view code and reference screenshots |
| Independent source preservation audit | Protected models, view models, reader engines/bridges/dispatch and AI execution paths unchanged; one explicitly audited ZIPReader atomic-publication exception |
| Action inventory | All existing literal accessibility identifiers retained; route/action contracts listed in the preservation matrix |
| Whitespace/patch checks | `git diff --check` passed at each published checkpoint |
| Build script syntax | `bash -n scripts/readr-ui-*.sh` passed |
| Workflow structure | YAML parsed locally; full targets and existing dependency graph retained |
| Swift syntax parsing | All 165 changed/new Swift files parsed without syntax errors using tree-sitter-swift; this does not type-check SwiftUI or replace an Xcode build |
| Compiler workaround compatibility | The eight existing CI-only initializer rewrites still match; their applied diff is retained as a build artifact |
| Contrast arithmetic | Shared light metadata ink on library canvas is at least 4.5:1; destructive text and dark Iris-button foregrounds strengthened without lowering existing test thresholds |

Source-level checks cannot establish tappability, actual typeface rendering,
screen composition, running engine behavior or network-provider success.

## Prepared executable verification

The workflow `.github/workflows/readr-interface-validation.yml` has two lanes:

1. Complete iOS 27 Release build, release-only resource check, unsigned IPA,
   SHA-256, source SHA, dependency lockfile and compiler log.
2. Complete Debug app/test build; 40 behavioral, appearance, contrast and EPUB cache regression suites;
   eight new UI scenarios, run serially on fresh iPhone and iPad simulators;
   screenshots/accessibility trees retained and exported from `.xcresult`.
   A companion lane imports and checks real TXT, Markdown, PDF and native
   Kindle backing files using the existing DEBUG bridge and a UI return path.

The UI scenarios cover library routes/actions, all settings/advanced AI entry
points, EPUB reading tools and sheets, dark mode, Hebrew, large text, AX5 with sync, landscape
and a deterministic chat presentation path. The latter uses the existing
DEBUG mock provider and is not evidence of a live AI service or local model.
Bundled deterministic fixtures are used because real local book fixtures are
not committed to GitHub.

## Remaining acceptance work

Complete the pending gates listed in the current acceptance table on the
connected Mac. Inspect each result, review exported screenshots against the
catalog and repeat affected checks after a correction. Do not mark the Asana
validation or delivery milestone complete until its actual evidence exists.

Live MLX model inference, Hebrew OCR recognition, external MCP/AI services and
WebDAV backend operations need their real configured environments for runtime
claims; visual route coverage and unchanged source are recorded separately.
