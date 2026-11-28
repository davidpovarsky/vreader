# Readr interface — validation record

Updated: 2026-11-29 (Asia/Hebron).
Baseline: `64bff5b4251c303b7718cbd4f025bf949a64070a` on `chatgpt/original-ui-ios26`.
Initial interface snapshot: `cd6fad74d53b5de627e937c007b8d2370335d275`.
Complete interface snapshot: `86c4f4d6abf61200fb559e9296c58b8a256241dc`.
Complete-interface snapshot tree: `67fe29b40667a37e2f5853db68d4d55eebf82f54`.

## Current acceptance record

The complete interface, final presentation fixes, dependency lock and generated
Xcode project are published on `chatgpt/readr-interface`. The application
snapshot is `5dc4b8af1834e0e390da37f0024e3e15c1f6c607`. Acceptance revision
`bd600f7a67a9283c39d64d4dac46268b157d2199` adds only the reviewed test corrections
and documentation. All **1,054 tracked application/resource files** were
verified byte-identical across those revisions, so successful unchanged UI
cases are retained rather than silently replaced with a new source variant.

| Gate | Observed result | Evidence and scope |
| --- | --- | --- |
| Complete corrected Debug app and test build | **Passed** | Cold build plus final incremental test build; all production dependencies retained |
| 38 selected regression suites | **468 passed, 0 failed, 0 skipped** | `completion-20261129-03/units/test-summary.json` |
| Existing DEBUG fixture regressions | **7 passed** | `completion-20261129-03/fixture-regressions/test-summary.json` |
| iPhone interface | **6 unaffected cases passed; 2 reruns executing** | Four standard cases, genuine system XXXL/Hebrew/landscape, and genuine system AX5 passed; chat and EPUB rerun after diagnosed harness issues |
| iPad interface | Pending | All eight cases required on the corrected harness |
| Real TXT, Markdown, PDF and native AZW3 files | Pending final rerun | Earlier diagnostic results below do not count as final acceptance |
| Visual review | **10 current iPhone PNGs reviewed; no new defect** | Original-byte hashes, full frames, AX5 fixes and RTL layout documented separately |
| Physical-device Release and exclusion gate | Pending final build | Full arm64 target and absence of DEBUG bridge/fixtures must pass |
| Final unsigned IPA delivery | Pending | Inspect built identity, payload, bytes and SHA-256 before delivery |

The unit rerun confirms the previously corrected contrast and search checks
and the deterministic reading-time concurrency checks. The first corrected
unit attempt had 467 passes and one fixed-delay reading-time failure. The test
now controls request completion order explicitly and retains every original
stale-result rejection assertion; no application behavior changed to make it
pass. The seven existing fixture regressions additionally passed after the
DEBUG-only seeder correction.

The first iPhone standard group had four passes and two recorded failures.
The chat case encountered an XCTest launch-process-ID failure under severe
Mac load while the app was alive in its normal run loop. The EPUB case
rendered the book and reached all seven chrome controls, then exposed a test
assumption: Annotations retains Export and native sheet dismissal, while TOC
and Display expose Close. The corrected test verifies those actual contracts
and requires each sheet to disappear before continuing. These two cases must
pass their recorded reruns; diagnosis alone is not a pass.

Final source preservation was independently checked across **all 954 app Swift
files**. Reversing only the established eight compiler-compatibility file
rewrites in memory produced an exact local/Mac match. Published app changes
comprise 154 presentation files and the DEBUG-only test seeder. No production
model, service, engine, bridge, routing or persistence file changed. See the
[reproducible source audit](SOURCE_AUDIT_2026-11-29.md) and the
[visual evidence inventory](VISUAL_REVIEW_2026-11-29.md).

Current evidence is retained outside the disposable `repo/build` directory,
under `final-validation/frozen-20261128-01`,
`final-validation/ui-diagnostic-20261128-02`, and
`final-validation/completion-20261129-03` in the isolated Mac task directory.
The first frozen manifest contains 1,928 source files and has SHA-256
`9cf067e867c7bbebcb7efd3404a1ead795bb6b2037ef3ccfadd999fc6665dbd4`.
The completion run retains source reconciliation, job-local build settings,
ordinary app-launch readiness checks, result bundles and group exports.
No simulator is driven by another agent while its XCTest invocation is active.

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
