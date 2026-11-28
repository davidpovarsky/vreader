# Readr interface — validation record

Updated: 2026-11-29 (Asia/Hebron).
Baseline: `64bff5b4251c303b7718cbd4f025bf949a64070a` on `chatgpt/original-ui-ios26`.
Initial interface snapshot: `cd6fad74d53b5de627e937c007b8d2370335d275`.
Complete interface snapshot: `86c4f4d6abf61200fb559e9296c58b8a256241dc`.
Complete-interface snapshot tree: `67fe29b40667a37e2f5853db68d4d55eebf82f54`.

## Current acceptance record

The complete interface, presentation corrections, dependency lock and generated
Xcode project are published on `chatgpt/readr-interface`. The current application
revision is
`2e51c4626a7fb24d61cf80325c0f6b277bd0b874`, tree
`d53de49be632a07ec2b2a4d22398132522fafcbc`. It includes the compact empty-chat
layout and explicit More-menu modal/escape accessibility semantics. The current
acceptance revision, `e6662670505f0a5ba43b86d6240740989d12b3b5`, adds only a
strict Book details destination check; its tree is
`3f782c3d99dcf7a281c42c1b69544de34daad923`. Run
`completion-20261129-05` is executing on that exact source. Runtime acceptance
of the last two presentation corrections is still pending below.

| Gate | Observed result | Evidence and scope |
| --- | --- | --- |
| Complete corrected Debug app and test build | **Passed through 3715796e; incremental 2e51 build pending** | Full production dependencies retained |
| 38 selected regression suites | **468 passed, 0 failed, 0 skipped, in two successive runs** | `completion-20261129-03/units/test-summary.json` at bd600f7a; repeated in `completion-20261129-04` at 3715796e |
| Existing DEBUG fixture regressions | **7 passed** | `completion-20261129-03/fixture-regressions/test-summary.json`; seeder unchanged afterward |
| iPhone library/settings/trait cases | **6 passed** | Four standard cases, genuine system XXXL/Hebrew/landscape, and genuine system AX5; affected components unchanged by the later reader fixes |
| iPhone mock AI chat | **Passed at bd600f7a; new Dark/compact-guidance checks pending** | Real composer/coordinator with the existing deterministic DEBUG provider; earlier screenshots used the Paper reader theme despite dark system appearance |
| iPhone EPUB tools | **Rendering, all seven chrome controls, TOC/Annotations/Display and Search passed; More still under correction** | 04 restores exact action IDs but fails strict hittability; no relaxed assertion |
| iPad interface | Pending | All eight cases required on the corrected harness |
| Real TXT, Markdown, PDF and native AZW3 files | Pending final rerun | Earlier diagnostic results below do not count as final acceptance |
| Visual review | **17 original PNGs reviewed, including one More diagnostic** | Compact empty-chat guidance required correction; its new capture is pending. The More diagnostic shows all six rows visually clear but is not interaction acceptance |
| Physical-device Release and exclusion gate | Pending final build | Full arm64 target and absence of DEBUG bridge/fixtures must pass |
| Final unsigned IPA delivery | Pending | Inspect built identity, payload, bytes and SHA-256 before delivery |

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

Visual review found that the medium-height chat sheet's fixed 60-point spacer
pushed empty-state guidance below the visible message area. The 2e51c462 change
uses a compact leading symbol/text row with the same guidance, dynamic headline
and wrapping. The original composer, callbacks and conversation state remain.
The augmented chat test selects the existing **Dark** reader theme explicitly,
asserts its selection, and requires visible guidance before sending a message.

### Source and evidence identity

Independent audit covers **all 954 app Swift files**. The new local source
identity is `c37d42edb159730c3216e0e9993faf676eebcbac718ae00d88a82cb2cee81088`.
The read-only Mac comparison at **2026-11-28T23:27:29.177768Z** on e6662670
matched this digest for both committed and normalized working source, with
zero mismatches. Normalization reverses only the eight established
compiler-compatibility file rewrites in memory; every complete patched file
matched the exact scripted transformation and all nine patterns matched once.
Published app changes
still comprise 154 presentation files and the DEBUG-only test seeder. No
production model, service, engine, bridge, routing or persistence file changed.
The [source audit](SOURCE_AUDIT_2026-11-29.md) retains each revision's separate
identity; historical screenshots are not relabeled as the newest build.

Fresh evidence is retained outside disposable `repo/build`, under
`final-validation/frozen-20261128-01`, `ui-diagnostic-20261128-02`,
`completion-20261129-03` and `completion-20261129-04` in the isolated Mac task
directory. The first frozen manifest contains 1,928 files and has SHA-256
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
| Independent source preservation audit | Protected models, services, view models, reader engines/bridges/dispatch and AI execution paths unchanged |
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
2. Complete Debug app/test build; 38 existing behavioral, appearance and contrast regression suites;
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
