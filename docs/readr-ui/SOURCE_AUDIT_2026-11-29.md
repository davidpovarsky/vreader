# Source preservation audit — 29 November 2026

**Result: PASS for the source checks described below. Runtime acceptance is a separate gate.**

Verified at **2026-11-28T22:42:01.287699+00:00** (29 November in the repository's +02:00 timezone).
The checkout was clean before this audit. This record was then added as documentation only;
it is not part of the application-source digest.

## Audited revisions and publication mapping

Repository: `davidpovarsky/vreader`. Implementation branch: `chatgpt/readr-interface`.

| Role | Commit |
| --- | --- |
| Original VReader baseline, `chatgpt/original-ui-ios26` | `64bff5b4251c303b7718cbd4f025bf949a64070a` |
| Initial complete presentation snapshot | `86c4f4d6abf61200fb559e9296c58b8a256241dc` |
| Main-actor smoke-test lifecycle correction | `ceafaf2e043b2a2489bb19f19a5957df0771ddd7` |
| Final accessibility, contrast, DEBUG fixture and regression corrections; parent is `ceafaf2` | `831ee50c216bc2ce3f77b735bb0882b4a4082ce7` |
| Exact Done-identity and enlarged-profile UI-test checks; parent is `831ee50c` | `20f573b4d52fbc09198d0df594ae1427c885d333` |
| **Audited published revision**; parent is `20f573b4` | **`5dc4b8af1834e0e390da37f0024e3e15c1f6c607`** |

The audited revision's tree is `26297a2d328e5f84d3e969afecbb5dd8966a89b1`.
The diff from its direct parent contains exactly one path:
`vreader.xcodeproj/project.pbxproj`. Therefore the application and test source
at `5dc4b8af` is identical to `20f573b4`; the last commit publishes the
generated Xcode project metadata.

| Generated project identity | Value |
| --- | --- |
| Bytes | 1,005,612 |
| Git blob | `ef84da295cbd3a8b7d08dd789db4908dde1e318b` |
| SHA-256 | `03f4c800c44e5742c172537ed440d93c675922487e9ede35dbd0df348bccdd6b` |

## Complete application-source identity

The audit covers **954 tracked Swift files under `vreader/`**.
The published source digest is:

```text
05b1f7245e2a6705d76bab31f02285d7d97da8bd5e64bd53e388b35f78a2ccde
```

Digest definition: sort repository-relative paths lexicographically; for every
tracked `vreader/**/*.swift` file feed UTF-8 path, NUL, exact file bytes, NUL
into one SHA-256 stream. The digest excludes tests, documentation, resources and
generated project metadata; those are not implicitly certified by this hash.

A read-only comparison of the Mac build checkout earlier in this validation
session produced the **same digest** after accounting for the eight exact
recorded compiler compatibility rewrites below. Normalization occurred in
memory; it did not restore files or change the build checkout. The Mac checkout
did not contain the baseline commit object, so the local checkout supplied the
baseline comparison and the complete normalized digest established application
source equality with the Mac.

The following reproduces the published-source digest from a clean checkout of
the audited revision:

```python
import hashlib
import pathlib
import subprocess

paths = subprocess.check_output(
    ["git", "ls-files", "--", "vreader"], text=True
).splitlines()
digest = hashlib.sha256()
for path in sorted(p for p in paths if p.endswith(".swift")):
    digest.update(path.encode("utf-8") + b"\0")
    digest.update(pathlib.Path(path).read_bytes() + b"\0")
print(digest.hexdigest())
```

## Protected source boundaries

The direct diff against the baseline contains **155 application paths**:
**154 presentation files** and **one explicitly approved DEBUG fixture file**,
`vreader/App/TestSeeder.swift`.

| Boundary/check | Verified result |
| --- | --- |
| `vreader/Models/` | No changed files |
| `vreader/Services/` in the published source | No changed files |
| `vreader/ViewModels/` | No changed files |
| Application bootstrap, storage identity and migration code | Unchanged; only `App/TestSeeder.swift` differs under `App/` |
| AI production/semantic execution paths and other non-presentation feature code | No changed files |
| Reader containers/engines, hosts, bridges, coordinators, routers, stores, mutators, notification/action helpers | No changed files matching the protected names; routing contracts below also compared byte for byte |
| Android and shared contracts | No changes under `android/` or `contracts/` |
| Unexpected files outside `Views/`, AI `UI/`, AI `Settings/`, and the documented DEBUG exception | None |
| Whitespace validation | `git diff --check BASELINE AUDITED_REVISION` passed |

This is a file/content boundary check, not an assertion that every view's
behavior can be established by path classification alone. The action inventory,
earlier detailed reader-block review and runtime scenarios remain documented
in [PRESERVATION_MATRIX.md](PRESERVATION_MATRIX.md) and
[VALIDATION.md](VALIDATION.md).

## Accessibility identifiers and bindings

Across the whole application, the audit extracted balanced
`.accessibilityIdentifier(...)` argument expressions, normalized whitespace,
and compared their occurrence counts as multisets:

| Check | Result |
| --- | --- |
| Baseline identifier-call occurrences | **456** |
| Audited identifier-call occurrences | **463** |
| Missing baseline identifier expressions/occurrences | **0** |
| Lost named Swift binding-token occurrences in changed source files | **0** |

These are occurrence counts, not counts of unique runtime elements. They do not
prove element visibility, layout, tappability, VoiceOver presentation, or
computed identifier values. The associated runtime checks must still pass.

## Seven byte-identical routing contracts

Each complete file below was compared with the baseline. The recorded blob is
the same at both revisions.

| File | Git blob | Result |
| --- | --- | --- |
| `vreader/Views/Reader/ReaderMoreMenuRow.swift` | `74b634ff4007e1932271bc2544e2d8cadfc6558b` | Identical |
| `vreader/Views/Reader/ReaderChromeButton.swift` | `057641fa173a45540829d1298252987c86d3263d` | Identical |
| `vreader/Views/Reader/ReaderNotifications.swift` | `6017d01e4f5bce50b8adfe07b60aba7d21567cf5` | Identical |
| `vreader/Views/Reader/SelectionPopoverActionRow.swift` | `43a8d82815b00645decb288e68dedab59b4fd1ff` | Identical |
| `vreader/Views/Reader/ReaderMorePopoverParts.swift` | `4144a9dbed39c754e56aa0eb7e5cbf5810cd8794` | Identical |
| `vreader/Views/Reader/Annotations/AnnotationsSheetRoute.swift` | `f82b042abf2b65e92ef554fc63db74afa4e298fb` | Identical |
| `vreader/Views/Search/SearchViewActions.swift` | `15dcf84336311815e87151fb1b9031ce6ff654bc` | Identical |

## Explicit DEBUG fixture exception

`vreader/App/TestSeeder.swift` is changed entirely within its existing
`#if DEBUG` boundary. During real Mac validation, reseeding a nonempty
disk-backed fixture exposed this pre-existing dependency cycle:

1. Main-actor application initialization waits synchronously for test seeding.
2. The detached seeder calls production book deletion.
3. Production deletion awaits the main-actor AI runtime.
4. The main actor is still blocked by initialization.

The fixture reset now uses a file-local persistence-actor helper. It deletes
the fixture books' reading sessions and statistics, deletes the Book records
with their existing cascades, removes custom covers, and saves the context.
It retains collection records and imported fixture files. It does not enter
the live AI runtime during fixture bootstrap.

**Production `deleteBook`, its notifications, awaited AI cleanup, app
initialization, persistence implementations and model contracts are unchanged.**
This fixture-reset helper is not a replacement for production-deletion tests.
Release exclusion must be confirmed by the release validation gate; the source
guard alone is not recorded here as a successful packaged-app check.

The separate `SearchViewReskinTests.clearDropsResults` correction replaces a
fixed 50 ms sleep with the existing bounded `pollUntil` helper and retains
all three original assertions.

## CI compatibility note: eight files, nine exact rewrites

`scripts/ci-preview-compile-patches.py` describes the existing build-checkout
compatibility transformations. Each original pattern matched the published
source exactly once. The Mac inspection matched the complete transformed
contents for all eight files, with **zero additional differences** inside
those files.

These rewrites move the same default dependency construction into the
initializer/function body and apply the recorded main-actor annotations.
They are reported as temporary build-checkout changes, rather than silently
counted as unchanged source. The published Models/Services preservation claim
above applies to the committed source before these recorded build rewrites.

| File | Replacement patterns | Verification |
| --- | ---: | --- |
| `vreader/Views/Reader/Bilingual/ReaderAIProvidersFlow.swift` | 1 | Exact template match |
| `vreader/Views/Settings/Diagnostics/DiagnosticsLogView.swift` | 1 | Exact template match |
| `vreader/Views/Settings/Diagnostics/DiagnosticsLogViewModel.swift` | 1 | Exact template match |
| `vreader/Views/Reader/FoliateHighlightMutator.swift` | 1 | Exact template match |
| `vreader/Services/TTS/HTTPSpeechSynthesizer.swift` | 1 | Exact template match |
| `vreader/Views/Reader/HighlightPopoverModifierBody.swift` | 1 | Exact template match |
| `vreader/Services/TTS/TTSService.swift` | 1 | Exact template match |
| `vreader/Services/Backup/WebDAVProviderFactory.swift` | 2 | Exact template match |

Only three of these files are under `Services/`; all three match the
recorded templates exactly. The other five are reader/settings integration
files. No arbitrary service or engine changes are permitted by this exception.

## Limits and runtime status

This audit ran read-only source, hash, Git-diff and pattern comparisons. It did
not compile, launch, or drive a simulator, and it did not change application
files or Git refs.

At the time this record was completed, the validation owner reported
**467 passed / 1 failed out of 468 unit cases**. The remaining failure was
the existing reading-time test's fixed 700 ms completion assumption under
concurrent load; its test-only correction uses explicit completion gates and
retains the stale-result rejection assertions. That correction is subsequent
to the audited revision and still requires publication and a runtime rerun.
It does not change the application-source digest above.

The other acceptance lanes cover 16 UI cases across iPhone/iPad, the seven
existing fixture tests, four imported-file format checks, and the
Release/exclusion result. **No all-green runtime claim is made by this source
audit.** Runtime results, screenshots, build identities and artifact hashes
belong in [VALIDATION.md](VALIDATION.md).

