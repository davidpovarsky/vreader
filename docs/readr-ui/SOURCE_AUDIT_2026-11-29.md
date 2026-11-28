# Source preservation audit — 29 November 2026

**Result: PASS for the source checks described below. Runtime acceptance is a separate gate.**

Local source checks were refreshed at **2026-11-28T23:21:09.068590+00:00**;
the current normalized Mac comparison passed at
**2026-11-28T23:27:29.177768+00:00** (29 November in the repository's +02:00
timezone). All 954 local application
Swift files match the current published revision. The Mac equality results
below apply to their named snapshots and are not carried forward across app
changes. Only this audit document was edited for the refresh; it is not part
of the application-source digest.

## Audited revisions and publication mapping

Repository: `davidpovarsky/vreader`. Implementation branch: `chatgpt/readr-interface`.

| Role | Commit |
| --- | --- |
| Original VReader baseline, `chatgpt/original-ui-ios26` | `64bff5b4251c303b7718cbd4f025bf949a64070a` |
| Initial complete presentation snapshot | `86c4f4d6abf61200fb559e9296c58b8a256241dc` |
| Main-actor smoke-test lifecycle correction | `ceafaf2e043b2a2489bb19f19a5957df0771ddd7` |
| Final accessibility, contrast, DEBUG fixture and regression corrections; parent is `ceafaf2` | `831ee50c216bc2ce3f77b735bb0882b4a4082ce7` |
| Exact Done-identity and enlarged-profile UI-test checks; parent is `831ee50c` | `20f573b4d52fbc09198d0df594ae1427c885d333` |
| Generated project publication; parent is `20f573b4` | `5dc4b8af1834e0e390da37f0024e3e15c1f6c607` |
| Deterministic reading-time regression correction and initial source audit | `5bf6d58ef54cf6db44f1bbfedd17f0f5ff2dd960` |
| Annotation-sheet dismissal check corrected to its existing Export-only contract | `bd600f7a67a9283c39d64d4dac46268b157d2199` |
| Passing regression and reviewed iPhone evidence recorded; documentation only | `81f58731a12501f57d49f55fa36af06d73b447a1` |
| More-menu accessibility containment; parent is `81f58731` | `ff5dccabc193b573c829bf876d83175fd42030b3` |
| Historical verified Mac source; strengthens only the More-menu UI test, app source identical to `ff5dccab` | `3715796e211c308347217b338aa215c025073516` |
| **Current audited published revision**: compact chat guidance, More-menu modality/escape and stronger visual checks | **`2e51c4626a7fb24d61cf80325c0f6b277bd0b874`** |
| **Current verified Mac/test revision**: exact Book details action and observed ScrollView destination; app source identical to `2e51c462` | **`e6662670505f0a5ba43b86d6240740989d12b3b5`** |

The current audited tree is `d53de49be632a07ec2b2a4d22398132522fafcbc`.
Its diff from parent `3715796e` contains exactly two application presentation
files, `vreader/Views/AI/AIChatView.swift` and
`vreader/Views/Reader/ReaderMorePopover.swift`, plus
`vreaderUITests/ReadrInterfaceSmokeTests.swift`. The UI test now explicitly
selects the existing Dark reader theme and checks visible empty-chat guidance;
no previous required identifier or assertion was removed.

The test-only follow-up `e6662670` has tree
`3f782c3d99dcf7a281c42c1b69544de34daad923`. Its direct-parent diff contains only
four added lines in `vreaderUITests/ReadrInterfaceSmokeTests.swift`: tap the
exact `readerMoreBookDetails` identifier, require the existing
`scrollViews["bookDetailsSheet"]` destination, and capture the opened sheet.
It changes no application bytes or existing assertions.

The earlier containment revision `ff5dccab` has tree
`3bd0bc07dff659f22822326acb1360139d657dfb` and changed exactly two presentation files:
`vreader/Views/Reader/ReaderMorePopover.swift` and
`vreader/Views/Reader/ReaderMorePopover+Rows.swift`. The entire change is two
`.accessibilityElement(children: .contain)` modifiers and one explanatory
comment. At that checkpoint these were the only application-source differences
from the earlier `5dc4b8af` audit. The current revision additionally changes
the chat empty-state composition and More-menu accessibility traits/action.

The historical verified Mac revision `3715796e` has tree
`f803fd3f8c1210e7622e273f68082fd2eac75d7b`.
Its diff from `ff5dccab` contains only
`vreaderUITests/ReadrInterfaceSmokeTests.swift`: the More-menu check now requires
each expected action identifier to be unique and hittable. No application
source changed in that follow-up, and no previous required identifier was removed.

The earlier `5dc4b8af` tree was `26297a2d328e5f84d3e969afecbb5dd8966a89b1`.
That commit added only the generated project relative to `20f573b4`. The same
generated project remains present, unchanged, at the current audited revision:

| Generated project identity | Value |
| --- | --- |
| Bytes | 1,005,612 |
| Git blob | `ef84da295cbd3a8b7d08dd789db4908dde1e318b` |
| SHA-256 | `03f4c800c44e5742c172537ed440d93c675922487e9ede35dbd0df348bccdd6b` |

## Complete application-source identity

The audit covers **954 tracked Swift files under `vreader/`**.
The published source digest is:

```text
c37d42edb159730c3216e0e9993faf676eebcbac718ae00d88a82cb2cee81088
```

Digest definition: sort repository-relative paths lexicographically; for every
tracked `vreader/**/*.swift` file feed UTF-8 path, NUL, exact file bytes, NUL
into one SHA-256 stream. The digest excludes tests, documentation, resources and
generated project metadata; those are not implicitly certified by this hash.

| Source checkpoint | Tracked app Swift files | SHA-256 |
| --- | ---: | --- |
| Historical `5dc4b8af` through `81f58731`, before explicit More-menu containment | 954 | `05b1f7245e2a6705d76bab31f02285d7d97da8bd5e64bd53e388b35f78a2ccde` |
| Historical `ff5dccab` and `3715796e`, with the two presentation-only containment modifiers | 954 | `4aace69cf97cdbbe88136814e83d95ab6ddd8ddc42718712135c95a55768450b` |
| Current `2e51c462` and `e6662670`, with compact chat guidance and explicit More-menu modality/escape | 954 | `c37d42edb159730c3216e0e9993faf676eebcbac718ae00d88a82cb2cee81088` |

The earlier read-only Mac comparison matched the historical digest after
accounting for the eight exact recorded compiler compatibility rewrites below.
That historical match is separate from the following later checkpoint.

The Mac checkout at `3715796e` was read-only verified at
**2026-11-28T23:13:08.103810+00:00**, after the validation owner completed
synchronization. Both its committed application source and all 954 normalized
working-tree Swift files produced the historical `4aace69c...` digest above,
with **zero source mismatches**. Its app-source Git diff contained exactly
the eight recorded compiler-compatibility files. Every complete patched file
equaled the exact scripted transformation of its committed counterpart; all
nine replacement patterns matched once. That proof applies to `3715796e`.

After the validation owner reconciled the new snapshot, a separate bounded
read-only comparison at **2026-11-28T23:27:29.177768+00:00** verified Mac HEAD
`e6662670505f0a5ba43b86d6240740989d12b3b5`. Both its committed source and all
954 normalized working-tree Swift files matched the current `c37d42ed...`
digest above, with **zero source mismatches**. The app-source Git diff again
contained exactly the eight recorded CI files, each complete file equaling
its exact scripted transformation; all nine patterns matched once. The
read-only comparison completed successfully and made no source or build changes.

Normalization reversed only those exact transformations **in memory** and did
not restore files or change the build checkout. Only hashes and match results
were returned. The local checkout supplies the original-baseline comparison
because the isolated Mac checkout does not contain that older baseline object.
This proves source identity, independently of the continued build and runtime
acceptance gates.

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
| Application whitespace validation | `git diff --check BASELINE AUDITED_REVISION -- vreader` passed |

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

### More-menu containment correction

The subsequent real EPUB UI run demonstrated why retaining identifier strings
is insufficient. The captured accessibility tree contained six correctly
labeled and positioned More-menu buttons, including Read aloud, but each
button exposed the ancestor identifier `readerMorePopover`. The actions were
rendered; the expected per-row accessibility identity was masked.

The validation owner inspected this captured evidence under
`final-validation/completion-20261129-03/iphone-rerun/screenshots/482D0E30-764C-4677-9E77-3B733EC816A2.txt`.
Commit `ff5dccab` adds explicit `.contain` behavior immediately before the
existing root and bilingual-cluster identifiers. Apple's
[SwiftUI containment documentation](https://developer.apple.com/documentation/swiftui/accessibilitychildbehavior/contain)
defines this behavior as retaining child accessibility elements inside a
container. The patch does not combine or ignore the row elements.

All row identifiers, notification payloads, notification-before-close order,
capability/bilingual gates, row order and host callbacks remain unchanged.
The existing UI identifier requirements are retained. The test-only follow-up
at `3715796e` additionally checks uniqueness and hittability, includes Auto-turn,
and checks the translation actions when their cluster is present. These checks
must pass on an actual rerun; this source audit does not substitute for that evidence.

### Subsequent presentation corrections at `2e51c462`

The next More-menu run exposed the individual action identifiers but reported
the first row as not hittable. Its diagnostic screenshot shows all six rows
fully visible. The existing More overlay is already after reader content and
chrome in the host ZStack, so no host/engine reordering was introduced.
The scoped correction adds `.accessibilityAddTraits(.isModal)` and
`.accessibilityAction(.escape, onClose)` to the existing contained menu.
[Apple documents the modal trait](https://developer.apple.com/documentation/swiftui/accessibilitytraits/ismodal)
as excluding nonmodal siblings from assistive navigation while the modal
element is visible. Escape invokes the existing close callback; row identifiers,
physical backdrop dismissal, layout, gates and notification routing are unchanged.
The runtime effect on the observed hit-test failure remains to be established.

A later bounded diagnostic on the earlier `3715796e` app confirmed that a
synthesized center tap did open Book details. The temporary probe had queried
an `Other` element, whereas the captured destination is a `ScrollView` with
the expected metadata and actions. Its initial negative result was therefore
a typed-query error, not evidence of a lost physical action. No speculative
border hit-testing change was published. The `e6662670` assertion uses the
observed destination type while retaining exact-ID action verification.

Separately, an actual medium-sheet empty-chat capture showed the decorative
glyph clipped and guidance outside the visible viewport. `AIChatView` now uses
a compact horizontal empty-state row in place of the fixed 60-point spacer and
vertical stack. The decorative glyph is fixed at 24 points. Both original
guidance strings, the book/general-chat condition, headline fonts, theme color,
`chatEmptyState`, bindings, message handling and callbacks remain unchanged.
An independent whole-file comparison confirmed that all source outside this
empty-state block and one explanatory comment is byte-identical to the parent.
The stronger existing chat scenario checks the selected Dark theme and visible
guidance in the medium sheet; a fresh capture is still required for visual acceptance.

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
source exactly once at `2e51c462`. The script itself is byte-identical to the
original baseline, with SHA-256
`48b517af334314c1db4009fa90e0ce2bcc1ed2166e3343e0277200e3230ac95e`.
The current Mac inspection at `e6662670` matched the complete transformed
contents for all eight files, with **zero additional differences** inside those
files, independently repeating the historical `3715796e` result. All subsequent
presentation corrections are outside these eight files and matched their
published bytes directly. The eight committed compatibility files and the
script remain unchanged at the current revision.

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

The validation owner subsequently reported **468/468 unit cases passed,
0 failures and 0 skipped**, across the full 38-suite concurrent run, plus
**7/7 existing DEBUG fixture regressions passed** at `bd600f7a`. The former
467/468 result remains historical failure evidence. The deterministic
reading-time correction is published at `5bf6d58e`, retains the stale-result
rejection assertions and passed within the full concurrent run.

These successful runs precede the two More-menu containment modifiers and do
not establish post-fix UI acceptance. The later iPhone run reached the More
menu and exposed the identifier-propagation failure described above. The
containment correction restored those IDs; the following run identified the
hittability issue described above. The current `2e51c462` modality/escape and
compact-chat corrections are published, with local source checks complete.
The current normalized Mac source comparison has passed. Actual runtime and
visual acceptance remain separate pending gates; prior snapshot results do
not establish their success.

The other acceptance lanes cover 16 UI cases across iPhone/iPad, the seven
existing fixture tests, four imported-file format checks, and the
Release/exclusion result. **No all-green runtime claim is made by this source
audit.** Runtime results, screenshots, build identities and artifact hashes
belong in [VALIDATION.md](VALIDATION.md).
