# Readr interface — validation record

Updated: 2026-11-29 (Asia/Hebron).
Baseline: `64bff5b4251c303b7718cbd4f025bf949a64070a` on `chatgpt/original-ui-ios26`.
Initial interface snapshot: `cd6fad74d53b5de627e937c007b8d2370335d275`.
Complete interface snapshot: `86c4f4d6abf61200fb559e9296c58b8a256241dc`.
Complete-interface snapshot tree: `67fe29b40667a37e2f5853db68d4d55eebf82f54`.

## Current gate: corrected Debug build passed; acceptance executing

The complete interface, final presentation fixes, dependency lock and generated
Xcode project are published on `chatgpt/readr-interface`. The app and UI-test
source snapshot is `5dc4b8af1834e0e390da37f0024e3e15c1f6c607`; its descendant
`5bf6d58ef54cf6db44f1bbfedd17f0f5ff2dd960` adds only a deterministic reading-time
test correction and the independent source audit. No app or UI-test source
changed in that descendant.

A new complete cold Debug build-for-testing passed on the corrected snapshot.
The first full 38-suite rerun executed 468 cases: **467 passed, 1 failed, 0
skipped**. The previously failing contrast and search checks both passed. The
remaining failure was an existing reading-time test that assumed concurrently
scheduled callbacks would finish within 700 ms. Its replacement explicitly
gates the old and new requests and retains the stale-result rejection checks;
the full suite must pass again before acceptance.

The corrected iPhone/iPad UI groups are executing. The first iPhone chat case
encountered an XCTest launch-process-ID failure while the Mac was heavily
loaded and the app itself was alive in its normal run loop. The standard
group finished with four passes and two recorded failures. The EPUB case
rendered the book and reached all seven chrome controls, then exposed a
test assumption: Annotations has its preserved Export trailing action and
native sheet dismissal, while TOC and Display have an explicit Close button.
The test now checks those actual contracts and requires each sheet to
disappear before continuing. Both affected cases must pass a rerun; neither
is counted as passed based on diagnosis alone.

Final source preservation was independently checked across **all 954 app Swift
files**. After reversing only the established eight compiler-compatibility
file rewrites in memory, local and Mac sources matched exactly. Published app
changes comprise 154 presentation files and the DEBUG-only test seeder. No
production model, service, engine, bridge, routing or persistence file changed.
See [the reproducible audit](SOURCE_AUDIT_2026-11-29.md).

Current evidence is retained outside the disposable `repo/build` directory,
under `final-validation/frozen-20261128-01` and
`final-validation/ui-diagnostic-20261128-02` in the isolated Mac task directory.
The frozen source manifest includes 1,928 files; its SHA-256 is
`9cf067e867c7bbebcb7efd3404a1ead795bb6b2037ef3ccfadd999fc6665dbd4`.
The final unit rerun, all 16 UI cases, seven fixture regressions, four reader
formats, Release rebuild and artifact delivery are still acceptance gates.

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

**The final corrected 38-suite, eight-case-per-device, four-format and Release
runs are pending.** No final all-green claim is made from these diagnostics.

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

Run the complete verification and Release lanes on the connected Mac,
inspect every build/test result, review exported screenshots against the
catalog, fix failures and repeat the affected checks. Do not mark the Asana
validation or delivery milestone complete until this evidence exists.

Live MLX model inference, Hebrew OCR recognition, external MCP/AI services and
WebDAV backend operations need their real configured environments for runtime
claims; visual route coverage and unchanged source are recorded separately.
