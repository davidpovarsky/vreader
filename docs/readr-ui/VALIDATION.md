# Readr interface — validation record

Date: 2026-11-27.
Baseline: `64bff5b4251c303b7718cbd4f025bf949a64070a` on `chatgpt/original-ui-ios26`.
Initial interface snapshot: `cd6fad74d53b5de627e937c007b8d2370335d275`.

## Current gate: blocked on an executable Mac environment

GitHub's [workflow page](https://github.com/davidpovarsky/vreader/actions/workflows/build-unsigned-ipa.yml)
reports that Actions has been disabled on this fork because of usage volume;
a repository maintainer can re-enable it. The initial interface snapshot has
no workflow run and no check run. The available cloud browser is signed out.

The new Mac server was not present in the connected host inventories. A
single targeted, noninteractive SSH check to the previously authorized Mac
timed out on port 22. No credentials, host keys or host access controls were
changed. This historical Mac has not been identified as the new build server.

**No Xcode compilation, simulator launch, rendered screenshot review, device
installation or new IPA has completed for this interface branch.** Earlier
builds of the base branch do not validate these changes.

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

The UI scenarios cover library routes/actions, all settings/advanced AI entry
points, EPUB reading tools and sheets, dark mode, Hebrew, large text, AX5 with sync, landscape
and a deterministic chat presentation path. The latter uses the existing
DEBUG mock provider and is not evidence of a live AI service or local model.
Bundled deterministic fixtures are used because real local book fixtures are
not committed to GitHub.

## Resume

Connect the actual new Mac with Xcode 27/iOS 27, or re-enable Actions through
an authenticated repository maintainer. Run the branch's complete workflow,
inspect every build/test result, review exported screenshots against the
catalog, fix failures and repeat the affected checks. Do not mark the Asana
validation or delivery milestone complete until this evidence exists.

Live MLX model inference, Hebrew OCR recognition, external MCP/AI services and
WebDAV backend operations need their real configured environments for runtime
claims; visual route coverage and unchanged source are recorded separately.
