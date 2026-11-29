# Readr interface — validation record

Updated: 2026-11-29 03:56:38 (UTC).
Baseline: `64bff5b4251c303b7718cbd4f025bf949a64070a` on `chatgpt/original-ui-ios26`.
Implementation branch: `chatgpt/readr-interface`; default branch unchanged.

## Current corrective status — 29 November 2026

**IN PROGRESS / NOT YET VISUALLY ACCEPTED.** The user rejected the earlier
interface after comparing six original screenshots. The structural component
correction is based on `6ed653de8c05f3a8f97424c7d7726f2c3555c8d4` and pinned
Readr `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`. The source map is in
[COMPONENT_PARITY_2026-11-29.md](COMPONENT_PARITY_2026-11-29.md).

Acceptance now requires actual Home/shelf/sidebar/reader component comparison
in addition to fresh functional validation. Native toolbar and split-view
state preservation, compact adaptations, all five reader themes, all formats
and the corrected provider screen need new runtime evidence. The previous
512 results and IPA below are historical and do not satisfy this new gate.

## Historical completed engineering acceptance (previous interface)

**Completed: 512 selected acceptance cases passed across 13 official result
bundles, with zero failures and zero skips.** The final run finished at
`2026-11-29T03:50:14.726418Z`. Full Debug compilation, complete unsigned
arm64 Release compilation, DEBUG bridge/fixture exclusion and ZIP integrity
all passed. Runner, watchdog and every recorded lane exited 0.

The final run is `completion-20261129-20`, started once at
`2026-11-29T03:09:50.627246Z` on immutable source
`b0e716dc214bda680f6053f7c312896ba7784250`, tree
`9fc256872af0169250aba9ff8b2621258ca44f1e`.
The application subtree is `578ad30e414e93834edef96cd359264df8455aa9`.
Later closeout commits contain documentation only and do not replace the
source actually compiled and tested.

The [final machine-readable record](FINAL_ACCEPTANCE_2026-11-29.json)
contains official completed result-bundle summaries, actual process/gate
exits, source/toolchain/lock identities and the inspected new Release package.
All 954 application Swift files were independently compared: after reversing
only eight baseline CI adapter files/nine exact patterns, zero mismatches
remain. The normalized application SHA-256 is
`ce0694bfa03307d782e249070ea6f749823638868475d4f801ee432280fa1eb4`.
The comparison ran at `54174771`; the application subtree is identical at
the tested harness commit `b0e716dc` and subsequent closeout documentation.

| Gate | Observed result | Scope |
| --- | --- | --- |
| Full Debug app/test build | **Passed** | Complete production dependencies and durable tests; companion format build also passed |
| Selected unit regression | **484/484 passed, 40 suites** | 0 failures/skips; selected gate, not all repository tests |
| DEBUG fixture lifecycle | **7/7 passed** | Four AZW3 fixture cases and three Markdown fixture cases, invoked once separately |
| iPhone interface | **8/8 passed** | Six standard cases, Hebrew/system XXXL/rotation, actual system AX5 |
| iPad interface | **8/8 passed** | Same ordinary/trait matrix on a fresh iPad Air 11-inch M3 |
| Native iPad window resizing | **1/1 passed** | Actual wide→572 pt→375 pt→1180 pt; same-session state, routes and loaded/restored chrome |
| Real-file formats | **4/4 passed** | TXT, Markdown, PDF and native Kindle; original file hashes, real render and Back-to-Library path |
| Independent source comparison | **Passed** | 954 Swift files; only documented baseline compiler adapter normalized |
| Visual review | **Complete** | 76 fresh final20 originals; 25 directly inspected and 51 verified exact-pixel judgment carries, plus root spot-checks |
| Full physical-device Release build | **Passed** | Full arm64 target, all production dependencies; no signing/physical-install claim |
| DEBUG exclusion and IPA integrity | **Passed** | Verified exclusions, ZIP integrity and 111 Payload entries |
| Artifact staging | **Verified; ready for handoff** | New IPA and safe matrix match Mac originals; all 79 gallery entries passed ZIP roundtrip checks |

Each final20 case is counted once. Historical final15 (511), controlled
focused19 (1), and overlapping focused ZIP regressions (29) are not added.
The 484 cases belong to the selected 40-suite gate, not every repository test.

### Current inspected Release artifact

| Field | Observed value |
| --- | --- |
| Filename | `vreader-readr-interface-ios27-unsigned.ipa` |
| Bytes | `36230879` |
| SHA-256 | `2e5c3893dc9da3492d292f7b37b160b616f01589fdbe3601ea238b53f28ede97` |
| Bundle identifier | `com.vreader.app` |
| Version/build | `3.67.7 (1049)` |
| Minimum OS | `27.0` |
| Architecture/device families | `arm64`; iPhone and iPad |
| SDK/toolchain | `iphoneos27.0`; Xcode 27.0 / 27A266a |
| Signing | Unsigned, `CODE_SIGNING_ALLOWED=NO` |
| Payload/ZIP | 111 entries; integrity passed |
| Dependency lock | 30 resolved pins, 8 direct declarations; unchanged |
| Lock SHA-256 | `2fcd5cc0c0fb524884f34196c6dad3b11feefd772ebe0819cf3b248edb46a7f0` |

The current package is staged at
`C:\ProgramData\SentinelX\uploads\vreader-readr-delivery-20261129\artifacts\vreader-readr-interface-ios27-unsigned.ipa`.
Its bytes and SHA-256 match the Mac original. It is **unsigned**:
this proves a completed device-target build and verified package, not
signing or physical installation. The iOS/iPadOS 27 minimum and Xcode 27
toolchain are inherited from the selected baseline; `project.yml` was not
raised by this redesign.

### Visual acceptance and handoff

The offline gallery `VReader-Readr-Interface-2026-11-29.zip` contains
**76 original PNGs and 79 total ZIP entries**: 28 iPhone interface captures,
28 iPad standard/trait captures, 16 native-window captures and four format
renders. Every selected capture belongs to final20 source `b0e716dc`.

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| Gallery ZIP | 44,117,886 | `eaaca6c6cbfadae6784911ad37796f8f8b985adb4c707617d7bb98822d5d0539` |
| Complete image manifest | 229,501 | `7b762132332759258858b8cc7877d6d42b7b4bdac2b26ac63240b8c27168074b` |
| Offline index | 81,944 | `f05ff92618eada47d3fa6d22a656b2f654fdd3991006a7dcd27a6a71b933072c` |
| Published visual report | 43,362 | `1dd2f844048298c47f14ff7ec3bb1e76d45f14dc624764dac01c77f23e16d04b` |

All archived originals and metadata files passed byte-count/SHA-256
roundtrip verification. Static inspection checked every relative image
reference, the absence of scripts/remote asset dependencies and original
EXIF orientation. This is not a separate browser runtime-test claim.
The complete primary manifest is marked `reviewStatus: "complete"`.
Controlled19 and source666 image sets remain separately preserved;
neither appears in the primary ZIP.

The safe final matrix is 43,131 bytes, SHA-256
`d702a1d733ce8c92646d9a25e7aef3a1ea821fcd85eddc8d7924ef296f73b380`.
Mac→Windows verification passed at `2026-11-29T03:53:42.6290855Z`.
Promotion of the new IPA to its generic filename was verified at
`2026-11-29T03:54:11.6148553Z`, with the old source666 IPA preserved.
Original gallery and package files are handed over through the user's
connected host; expiring private download URLs are not committed to GitHub.

Optional publication of binary screenshot previews to GitHub was stopped
by automatic approval review, which required explicit authorization for
exporting private-source images to that destination. No image commit or
branch reference was published. The complete unchanged-image gallery is
the separate handoff path; no alternate image-upload route was attempted.

The [visual report](VISUAL_REVIEW_2026-11-29.md) records actual capture
source, device traits, direct review or verified exact pixel matches and
exclusions. Original PNG bytes are retained without editing or relabelling
an older capture as a new source. The offline gallery opens from extracted
`index.html`; it needs no server or network request.

### Native windows, restored chrome and test contracts

Runtime investigation found two presentation defects: a restored reader bar
could sit at screen y=0, and native iPad window controls could cover
Library Settings/Reader Back in a narrow window. Commit `2c0c1fa7` changes
only `ReadrDesign.swift`, `ReaderTopChrome.swift` and `LibraryNavBar.swift`.
The bar reads its attached window's public top safe area and horizontal
margin geometry. Per-side maximum padding is applied once and respects RTL.
No engine, web CSS, global inset resolver, scene behavior, model or
reading-position callback was replaced.

Controlled focused19 passed 1/1 with zero failures/skips before final20.
It measured real windows of 1180×820, 572×800.5 and 375×800.5 points in one
session and restored the wide sidebar. Book identity, list/sort choices,
settings navigation, original More rows, reader tools and return paths
remained usable. Loaded visible and four restored captures were byte-identical
within that run, with Reader Back at y=32 points. The separate
[controlled record](WINDOW_ACCEPTANCE_2026-11-29.json) retains its source541
provenance, measurements, original images and review decisions.

The same durable case passed inside final20 in **423.199 seconds**, official
1 passed / 0 failed / 0 skipped. The published validation script exited 0
at `2026-11-29T03:37:15Z`. All 26 named final20 window originals were verified.
The fresh loaded-visible and four restored frames again have identical
bytes within the run: 338,957 bytes each, SHA-256
`dfcf03f69742f451f7fb0a5fa31d03d1c7eecd5552de93a038f5da3881cb6f82`.
Root independently viewed the restored frame and checked those five metadata
identities; the visual reviewer inspected changed states and verified the
remaining selected narrow/minimum/widened frames against reviewed originals.

The final20 AX records independently reproduce 572×800.5, 375×800.5 and
1180×820-point windows. In the minimum window, Settings is [469,42,44,44]
and Reader Back is [469,32,44,44] in screen coordinates. Loaded/restored
wide Back frames are [14,32,62,44], and the Chapter One heading stays
[16,119,190,40]. Root independently compared the four top-row frames
and heading arrays before/after restoration: exact matches.
The safe geometry record is 7,601 bytes, SHA-256
`f5c9c9546b1fd9eade6eb2917621950cab14d1ddeaf0ea4db2a61f5074fd080f`,
and is included in the final acceptance record.

The small running chapter divider retains its baseline partial overlap
under visible floating chrome. Hiding chrome exposes it. Main headings/body
stay stable during the tested hide/restore sequence; this is not a claim
that every document pixel is unobscured while overlay controls are visible.

Failed diagnostics17/18 remain failures. Native-sheet frame checks reported
42.1227 and 42.7692 screen-coordinate points for an authored 44-point control
because the composited sheet used a scaled screen frame. The durable test
corrects four supplemental native-sheet helper call sites to verify exact
unique ID, enabled/hittable/nonempty frame inside the real window and actual
destination/dismissal. App-bar and More-row 44-point checks remain, along with
all 65 original Smoke assertions and the original unchanged test prefix.
No native unscaled hit-region measurement or manual VoiceOver result is
inferred from that corrected screen-coordinate predicate.

### Scope and environment-dependent verification

The required interface, build, test and visual gates are complete within
the recorded scope. The evidence has the following boundaries:

- AI presentation uses the existing deterministic DEBUG provider through
  actual composer/coordinator/render paths. Live AI/MCP/WebDAV services and
  local MLX inference were not exercised.
- Actual Hebrew-locale RTL, rotation and system Dynamic Type/AX5 were tested.
  Retained English labels are not a new Hebrew localization. Hebrew OCR
  recognition and manual VoiceOver traversal were not established.
- Same-session native window resizing covers the recorded geometries,
  not every narrow RTL combination or every possible iPad window.
- Real TXT, Markdown, PDF and native Kindle-route files were imported and
  rendered. The `mini-azw3` fixture contains MOBI data, not a separate KF8
  sample. Format cases permit up to three settling attempts; this is not
  generalized retry-free cold-open proof.
- The separate cold11 EPUB check confirmed absent cache and no-retry first
  settle on the unchanged atomic-publication code; it remains distinct
  from the final matrix.
- No physical-device install or App Store distribution was performed.

## Historical final15 acceptance

Original final15 ran from `2026-11-29T00:59:04.345606Z` to
`2026-11-29T01:35:36.560904Z` on
`666ee77be0bace35842e2fb3e0b9e62f3d4eefde`, tree
`b395b5a38174330004623d244f2ee5d0ef85162f`. Its 511 cases, 14 official bundles
and Release gates passed. Application digest
`62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0`
and app subtree `fc2df4fe628d2afe19288c0669b582a8ecb6751b` identify that
earlier source and must not replace final20. The immutable
[511-case matrix](ACCEPTANCE_MATRIX_2026-11-29.json) retains its original
checkpoint and pending supplement field as historical evidence.

Its original IPA was 36,217,378 bytes, SHA-256
`0f42c4bd8a1ed13ad328ab7eb888933316e3297e38ea1120b750fa8bab229286`.
It is archived as
`artifacts/vreader-readr-interface-ios27-unsigned-666ee77-matrix15.ipa`;
the generic IPA filename now refers to the new final20 package above.
The historical `acceptance-summary-matrix-511.json` remains 29,439 bytes,
SHA-256 `12bb9510621065a6c62489efa74ef5f478e6e8949c55448e2dbe36277da3857d`.

The investigations below retain original timing, source identities, failures
and scope. References to then-current or pending work describe those historical
checkpoints. Completed acceptance above supersedes pending status without
relabelling any earlier failure as a pass.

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

## Earlier static and source checks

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

## Reproduce the completed verification

Use the [runbook](README.md#reproduce-verification-and-the-device-build)
from a fresh checkout of the recorded source. The completed local sequence
composes `scripts/readr-ui-validate.sh`, a separate once-only invocation
of seven existing DEBUG fixture cases, `scripts/readr-ui-formats.sh` and
`scripts/readr-ui-ipa.sh`. The runbook includes the owned-simulator guard,
explicit Debug/test-without-building environment and official 7/0/0 count gate.
Apply the baseline compiler adapter only once.

The durable script builds the required app/test sources, selects 40 suites,
runs eight standard/trait cases per owned device and then the exact iPad
native-window case. It restores actual system Large before that case.
Prior lane failures remain failures; both suite and exact-case pass lines
are required, so missing/skipped/zero-test output cannot pass the window gate.

Results, original screenshots, source/lock identities and logs are retained
outside disposable simulator directories. Teardown removes only simulators
owned by the run. Do not drive the same simulator concurrently or substitute
an earlier result bundle for the recorded source.

## Completion and interpretation

The required implementation, selected acceptance, native-window, visual
review and current Release/package gates are complete as recorded
above. Verified artifacts are staged for handoff. Original final15 and earlier investigations remain separate history.

Live MLX inference, Hebrew OCR recognition, external MCP/AI/WebDAV services,
manual VoiceOver traversal and physical installation retain their real
environment prerequisites. Source preservation and route coverage do not
establish an unexercised backend's runtime behavior.
