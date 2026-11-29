# Readr interface — validation record

Updated: 2026-11-29 (Asia/Hebron).
Baseline: `64bff5b4251c303b7718cbd4f025bf949a64070a` on `chatgpt/original-ui-ios26`.
Initial interface snapshot: `cd6fad74d53b5de627e937c007b8d2370335d275`.
Complete interface snapshot: `86c4f4d6abf61200fb559e9296c58b8a256241dc`.
Complete-interface snapshot tree: `67fe29b40667a37e2f5853db68d4d55eebf82f54`.

## Current acceptance record

The complete interface, presentation corrections, dependency lock and generated
Xcode project are published on `chatgpt/readr-interface`. The current application
revision is `e9cd2441fe5f3e83563b05e2674c794e0a943894`, tree
`1678b87a23d1b7bc2f630a7065c3e1da793eeb6b`. It contains the two isolated atomic
cache-write corrections in ZIPReader, each preceded by an observed failing
held-reader regression. The five-suite fixed-version run passed 29/29 and
genuine cold-open11 passed without retry. The latest test-only checkpoint is
`21f38336b23242ecaec17ede7e5e01ad286fd696`, tree
`9f1aad4c66962b8baf9f56bd5176a21c881da862`. It corrects the More container's
native accessibility type while leaving every application byte unchanged.
Run `completion-20261129-09` passed the actual-Dark chat case and stopped the
EPUB case at that container query. Continuation `completion-20261129-12`
starts with the corrected EPUB case, then the remaining gates. Complete
interface acceptance and the IPA remain pending.

| Gate | Observed result | Evidence and scope |
| --- | --- | --- |
| Complete corrected Debug app and test build | **Passed at e9cd2441** | Full production dependencies retained; run 06 was a real build pass, not a runtime pass |
| Original 38 selected regression suites | **468 passed, 0 failed, 0 skipped, in two successive runs** | `completion-20261129-03` at bd600f7a and `04` at 3715796e; not a substitute for the new EPUB regression |
| Final 40 selected regression suites | Pending | Retains all 38 original suites and adds ZIPReader and URL-prefix/cold-parser coverage; expected 484 cases, subject to the actual result bundle |
| Existing DEBUG fixture regressions | **7 passed** | `completion-20261129-03/fixture-regressions/test-summary.json`; seeder unchanged afterward |
| iPhone library/settings/trait cases | **6 passed** | Four standard cases, genuine system XXXL/Hebrew/landscape, and genuine system AX5; later reader fixes do not change their components |
| iPhone mock AI chat | **Passed on e9cd2441 in 62.4 seconds** | completion09: explicit Dark theme, visible/hittable compact guidance, real composer submission and rendered answer using the existing deterministic DEBUG provider |
| iPhone EPUB tools | **completion09 stopped at a test element-type mismatch; corrected rerun pending** | Loading and native Annotations dismissal passed. The visible More container exposes native type Alert; the test queried Other. No row hittability or Book details acceptance is inferred from the stopped case |
| EPUB regression RED/GREEN | **Both deterministic RED→GREEN contracts verified; final 29/29 passed** | Actual failed assertion: the held reader received mixed old/new bytes; the eight-parser integration passed the baseline run. Five focused suites passed the first correction; the bulk held-reader case then failed separately, and the two-site correction now passes all 29 focused cases |
| Genuine cold EPUB first open | **Passed on final source e9cd2441** | Cold11: cache count 0, no retry, clean first settle 00:20:36Z; actual new PNG matches the independently reviewed readable frame |
| iPad interface | Pending | All eight cases required on the corrected source/harness |
| Real TXT, Markdown, PDF and native AZW3 files | Pending final rerun | Earlier diagnostics do not count as final acceptance |
| Visual review | **26 capture records reviewed; four final-source images accepted** | Includes the three successful actual-Dark chat frames and final cold-open11. Manifest remains partial; failed/diagnostic frames are excluded |
| Physical-device Release and exclusion gate | Pending final build | Full arm64 target and absence of DEBUG bridge/fixtures must pass |
| Final unsigned IPA delivery | Pending | Inspect built identity, payload, bytes and SHA-256 before delivery |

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
and supplies Escape through its unchanged `onClose` callback. Its actual
hittability remains a required gate, not an assumed pass.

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
review passed; those later checks still require a successful rerun.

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

### Source and evidence identity

Independent audit covers **all 954 app Swift files**. At e9cd2441 the published
source identity is
`dcb3b6118e9929d0cda60cde9fc1df5518f315793d683fd16af4747d681bf0b0`.
The direct read-only comparison at 2026-11-29T00:16:10.680232Z matched published
and normalized Mac digests, with zero mismatches across all 954 files. The
eight existing CI files exactly matched their nine scripted transformations.
Both ZIP atomic changes matched published bytes directly and remained in the
digest; neither correction was normalized away.

Current changed app paths are 154 presentation files, one DEBUG fixture-reset
file and one production ZIPReader file containing two write-site corrections.
Models, view models, schema, preferences, engine selection, bridges and routing
contracts remain unchanged. The full project specification is byte-identical
to the original baseline, including iOS 27, app identity/version and every
direct dependency declaration. The preceding 71af/1e test-only source matched
historical digest `68df6b719fdd073d21ab097e1148e0d2d7e6277b5045e3df0a0f37c81e25f4ca`
in its independent Mac comparison at 2026-11-29T00:02:49.144556Z.

The earlier direct Mac comparison at 2026-11-28T23:27:29.177768Z on e6662670
matched historical digest `c37d42edb159730c3216e0e9993faf676eebcbac718ae00d88a82cb2cee81088`
for both committed and normalized source with zero mismatches. That identity
remained unchanged through the test-only `98dff323` checkpoint. Normalization
reverses only the eight established compiler-compatibility rewrites in memory;
those build-only files are distinct from the newly published ZIPReader fix.
The [source audit](SOURCE_AUDIT_2026-11-29.md) retains each revision’s separate
identity; historical screenshots are not relabeled as the newest build.

Fresh evidence is retained outside disposable `repo/build`, under
`final-validation` in the isolated Mac task directory. This includes the
frozen/diagnostic runs, completions 03–06, EPUB atomic regression 08, genuine
cold-open 09, the separate bulk-publication regression 10, final cold-open11,
completion09 and the completion12 continuation. The first frozen manifest
contains 1,928 files and has SHA-256
`9cf067e867c7bbebcb7efd3404a1ead795bb6b2037ef3ccfadd999fc6665dbd4`;
that is a historical manifest, not the identity of the latest presentation
corrections. Result bundles, group exports, source reconciliation, job-local
build settings and ordinary launch-readiness checks accompany each run.
Only the validation owner drives its simulator while XCTest is active.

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
