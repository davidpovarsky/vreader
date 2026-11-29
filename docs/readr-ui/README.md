# Readr interface for VReader

Branch: `chatgpt/readr-interface`.

This is a presentation refresh of the existing VReader app, based on Readr's
implemented Marginalia design. It keeps VReader's reading engines, library,
storage, AI tools, semantic search, OCR, MCP, translation, speech, sources,
permissions and backup paths.

## Verification checkpoint

The complete final15 matrix finished at 2026-11-29T01:35:36Z on app/test
revision `666ee77b`: **511 selected acceptance tests passed**, with zero
failures or skips. The full unsigned arm64 Release build, DebugBridge/fixture
exclusion and packaged ZIP integrity gates also passed.

The inspected `vreader-readr-interface-ios27-unsigned.ipa` is 36,217,378 bytes,
`com.vreader.app`, version 3.67.7 (1049), minimum iOS/iPadOS 27.0, for iPhone
and iPad. It remains unsigned and has not been installed on a physical device.
The genuine iPad window/reader-overlay supplement, final visual review and
artifact handoff are in progress. See the [validation record](VALIDATION.md)
and immutable [511-case matrix](ACCEPTANCE_MATRIX_2026-11-29.json) for exact
results, artifact SHA-256 and scope.

## Design and preservation

- [Design catalog](DESIGN_CATALOG.md): source-backed colors, typography,
  geometry, components, states, responsive behavior and VReader adaptations.
- [Preservation matrix](PRESERVATION_MATRIX.md): existing feature/action
  inventory, protected implementation boundaries and verification checklist.
- [Independent source audit](SOURCE_AUDIT_2026-11-29.md): comparison of all
  954 app Swift files, retained actions/bindings and exact build-only patches.
- [Readr attribution](READR_NOTICE.md): pinned reference and MIT notice.
- [Validation record](VALIDATION.md): evidence, actual results and blockers.
- [Visual review](VISUAL_REVIEW_2026-11-29.md): original screenshot identities,
  device/trait coverage, observed layout corrections and review results.

## Scope

The library gains adaptive book grids and an additional sidebar in wide iPad
windows. The original source menu, toolbar actions, native list swipe actions,
collections, tags, series, HebrewBooks, OPDS and book context menus remain.
Reader tools and settings keep their complete options. The AI and translation
surfaces adopt the same paper-and-ink language, with Iris reserved for AI.

All five reading themes and all stored typography/background choices remain.
The refreshed interface adapts around them; there is no data/schema migration.

Runtime verification also exposed a concurrent EPUB cache-publication failure.
Two isolated write sites in `ZIPReader.extractEntry` and `extractAll` now
publish completed files atomically, covering reader/TOC extraction and the
importer’s background extraction. Parser algorithms, cache keys, engine
selection and document bytes remain intact. The preservation matrix and audit
record this production Services exception explicitly, alongside the DEBUG
fixture correction. The validation record contains the separate pre-fix
failure and post-fix gates.

The reader container also has one presentation-only accessibility modifier:
while More is visible, its menu receives usable hit targets and the underlying
reader is excluded from those targets. The engine remains mounted. Native
Book details and both dismissal paths restore reader interaction. The focused
check and final15 EPUB acceptance case passed on the exact published app.

This remains an isolated interface preview on `chatgpt/readr-interface`; the
default branch has not been merged or changed. The validation record separates
compiled builds, executed tests, visual inspection and unconfigured external
services, with exact source revisions for the evidence.

## Reproduce verification and the device build

Use Bash in a fresh isolated checkout of the recorded revision, on a Mac with
the iOS 27 toolchain. The compatibility script is the existing baseline build
adapter and must be applied once; do not run it again over already patched
files. Its temporary changes belong to the build evidence, not the published
app source. Sourcing the toolchain script preserves its job-local Xcode choice.

```bash
source scripts/readr-ui-toolchain.sh
mkdir -p build/readr-ui
python3 scripts/ci-preview-compile-patches.py
git diff -- vreader > build/readr-ui/compiler-compatibility.patch
xcodegen generate --spec project.yml
bash scripts/readr-ui-validate.sh
bash scripts/readr-ui-formats.sh
bash scripts/readr-ui-ipa.sh
```

The verification scripts own fresh simulators and run their lanes serially.
Do not drive a simulator while its tests are active. The IPA script builds the
full physical-device Release target, verifies that DEBUG bridge/fixture
resources are excluded, and packages `Payload/vreader.app` with a SHA-256.
The resulting IPA is unsigned and needs the user's existing signing/install
method. A simulator test result does not establish installation on a physical
device. Final built identity, results and artifact hashes belong in the
[validation record](VALIDATION.md).
