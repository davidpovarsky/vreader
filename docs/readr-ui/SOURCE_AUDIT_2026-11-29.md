# Source preservation audit — 29 November 2026

> **Completed current acceptance — 29 November 2026:** Final20 passed **512 selected cases across 13 official result bundles, with 0 failures and 0 skips**. The full unsigned Release build, DEBUG exclusion, package integrity, source audit, and documented visual review are complete. The [completed final ledger](#completed-final-acceptance) records the actual tested source, new IPA, and offline gallery. Earlier dated pending/in-progress statements below are preserved interim history, not the current status.

**Result: PASS for the source checks described below. Runtime acceptance is a separate gate.**

Local source checks for `0b10515f` were refreshed at
**2026-11-29T00:57:57.112755+00:00**. All 954 local application Swift files
match the published revision. Its one-line reader-container accessibility
correction changes the application digest. The separate normalized Mac
comparison at test-only `666ee77b` passed at
**2026-11-29T00:59:21.251728+00:00**, with zero source mismatches.
The completed `e9cd2441` comparison at
**2026-11-29T00:16:10.680232+00:00**, with zero source mismatches, remains
historical evidence and is not carried across the new app change.

The current source includes an explicitly scoped presentation-only change in
`ReaderContainerView`, the DEBUG fixture exception and one production Services
correctness exception. Both ZIP write-site corrections passed **29/29 targeted
GREEN** and a fresh **cold-open 11** check at `e9cd2441`. Completion 12 then
exposed the More-menu hit-target problem after the native Alert query passed.
Controlled diagnostic **14b passed** with the exact one-line candidate later
published at `0b10515f`: all six original actions were hittable, native Book
details opened, and both sheet and backdrop dismissal restored the reader.
Test-only `666ee77b` adds durable lifecycle checks without removing any prior
assertion. The complete 16-UI/484-unit/7-fixture/4-format/Release acceptance
run remains a separate pending gate. Only this audit document was edited for
this refresh; it is excluded from the application-source digest.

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
| Presentation checkpoint: compact chat guidance, More-menu modality/escape and stronger visual checks | `2e51c4626a7fb24d61cf80325c0f6b277bd0b874` |
| Directly hashed Mac/test revision: exact Book details action and observed ScrollView destination; app source identical to `2e51c462` | `e6662670505f0a5ba43b86d6240740989d12b3b5` |
| Six-document evidence checkpoint; app/tests unchanged | `ec73c508f778f08ddcb016ca6abf8a6443771a65` |
| Historical source-equivalent Mac/test revision: chrome reveal and native sheet-grabber test navigation | `70da23bc5fc53ca133fde5fcf997c4fde9767fb2` |
| Test-only torn-read and eight-parser cold-open regressions, plus Back-sentinel helper | `b2c7c51f923c2582baf469d6f79ac09e2c517806` |
| Test-only throwing-read macro correction and 40-suite selection; observed deterministic RED | `98dff323064070d7d34fec7d8c339785257833b7` |
| Historical audited published and normalized Mac revision: atomic publication in `ZIPReader.extractEntry` only | `71af273d15c761412a9cd964e92e989674256917` |
| Test-only bulk held-reader regression and import pre-extractor integration participant; app unchanged from `71af273d` | `1e1cbe933cdf551efaac5901018e8d61a7b131f3` |
| Documentation checkpoint recording single-entry GREEN and cold-open 09; app/tests unchanged | `75cd57e07c5180ca2094e002cffaf95ca0afda88` |
| Historical audited published and normalized Mac revision: atomic publication also in `ZIPReader.extractAll` | `e9cd2441fe5f3e83563b05e2674c794e0a943894` |
| Test-only native Alert query for More; application source unchanged from `e9cd2441` | `21f38336b23242ecaec17ede7e5e01ad286fd696` |
| **Current audited application revision**: one presentation-only accessibility modifier on the existing reader-content Group | **`0b10515f7c201c3f83043b734ca7acb0da5487df`** |
| **Current directly normalized Mac/test revision**: durable modal hit-target and reader-restoration checks; application source unchanged from `0b10515f` | **`666ee77be0bace35842e2fb3e0b9e62f3d4eefde`** |

The current audited application tree is
`6d7dfac17b6a9df96f5b677b81748689011dea50`, with parent
`88304404d120b598368e6991f829e519b26d36da`. The entire direct-parent diff adds
one line to `vreader/Views/Reader/ReaderContainerView.swift`:
`.accessibilityHidden(showMorePopover && isChromeVisible)` immediately after
the existing engine-content Group. The whole file equals the original VReader
baseline after removing that single added line; its SHA-256 is
`540af6be7efe670d2d8c0900438aabbaaae0536d809c710cc40f57ebc30c0791`.

The test-only follow-up `666ee77b` has tree
`b395b5a38174330004623d244f2ee5d0ef85162f` and direct parent `0b10515f`.
Its reviewed changes are confined to `ReadrInterfaceSmokeTests.swift` and
`ReadrInterfaceTestSupport.swift`; the durable checks and their preservation
review are detailed below. They do not change application source.

The historical atomic-publication tree at `e9cd2441` is
`1678b87a23d1b7bc2f630a7065c3e1da793eeb6b`, with
parent `75cd57e07c5180ca2094e002cffaf95ca0afda88`. The entire direct-parent
diff is one additional line in `vreader/Services/EPUB/ZIPReader.swift`:
`extractAll` now writes with `options: .atomic`. The earlier `71af273d`
change applied that option only to `extractEntry`; its tree was
`32e67cd0afd582f44b50421fa021a7d8a1e8fe25`, with parent `98dff323`.
Both observed negative regressions and remaining acceptance gates are
recorded in the explicit production exception below.

The earlier test-only revision `21f38336` has tree
`9f1aad4c66962b8baf9f56bd5176a21c881da862` and direct parent `e9cd2441`.
Its complete diff contains only `vreaderUITests/ReadrInterfaceSmokeTests.swift`.
The independently checked diff is empty for all application files,
`project.yml`, `vreader.xcodeproj/`, scripts and workflows. It changes the
More-container query to its observed native Alert type and adds a uniqueness
assertion; the preserved action requirements and runtime limit are detailed below.

The test-only follow-up `1e1cbe933` has tree
`7babe5db8f5d70a38ac4286f0e62765090408ba0` and parent `71af273d`. Its entire
diff contains only `vreaderTests/Services/EPUB/ZIPReaderTests.swift` and
`vreaderTests/Services/EPUB/EPUBParserTests.swift`; its application-source diff
is empty. Those two reviewed regression amendments did not change production
code. The later `e9cd2441` production correction followed their observed bulk RED.

The earlier presentation checkpoint `2e51c462` has tree
`d53de49be632a07ec2b2a4d22398132522fafcbc`.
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

The earlier test revision `70da23bc` has tree
`f24a5a286542e629a1d1e7aafb46e0dd9c28bee6`. Its parent `ec73c508` publishes only
six documentation files. The direct-parent diff for `70da23bc` changes only
`ReadrInterfaceSmokeTests.swift` and `ReadrInterfaceTestSupport.swift`.
An independent balanced-expression comparison found all **55 existing Smoke
assertions** and all **11 existing Support assertions** unchanged, with four
strict helper assertions added and no test methods removed.

At `70da23bc`, the reveal helper toggles chrome only when its control is absent, then
requires hittability within eight seconds. The annotations test drags the
observed native `Sheet Grabber` instead of swiping scrollable sheet content;
the helper requires one hittable grabber and sufficient downward drag distance.
The existing Export, sheet-disappearance, More-menu uniqueness/hittability,
Book details destination, Dark-theme and chat-guidance assertions remain intact.
These are test-navigation changes and do not alter production behavior.

The later test-only `b2c7c51f` uses the shared top Back button, whose presence
directly follows chrome visibility, as that sentinel. It adds mandatory Back
hittability within eight seconds and retains mandatory Contents hittability,
with an explicit readiness-budget change from eight to 25 seconds. Contents
also depends on a successfully loaded document, so it cannot by itself decide
whether shared chrome is hidden. The helper retains all action, Export,
disappearance, More-menu and destination assertions. This distinction does
not resolve or conceal the separate EPUB parsing failure described below.

The earlier containment revision `ff5dccab` has tree
`3bd0bc07dff659f22822326acb1360139d657dfb` and changed exactly two presentation files:
`vreader/Views/Reader/ReaderMorePopover.swift` and
`vreader/Views/Reader/ReaderMorePopover+Rows.swift`. The entire change is two
`.accessibilityElement(children: .contain)` modifiers and one explanatory
comment. At that checkpoint these were the only application-source differences
from the earlier `5dc4b8af` audit. Later revisions additionally change the chat
empty-state composition, More-menu accessibility traits/action and the single
explicit ZIP cache-publication line.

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
62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0
```

Digest definition: sort repository-relative paths lexicographically; for every
tracked `vreader/**/*.swift` file feed UTF-8 path, NUL, exact file bytes, NUL
into one SHA-256 stream. The digest excludes tests, documentation, resources and
generated project metadata; those are not implicitly certified by this hash.

| Source checkpoint | Tracked app Swift files | SHA-256 |
| --- | ---: | --- |
| Historical `5dc4b8af` through `81f58731`, before explicit More-menu containment | 954 | `05b1f7245e2a6705d76bab31f02285d7d97da8bd5e64bd53e388b35f78a2ccde` |
| Historical `ff5dccab` and `3715796e`, with the two presentation-only containment modifiers | 954 | `4aace69cf97cdbbe88136814e83d95ab6ddd8ddc42718712135c95a55768450b` |
| Historical application source, unchanged from `2e51c462` through `98dff323` | 954 | `c37d42edb159730c3216e0e9993faf676eebcbac718ae00d88a82cb2cee81088` |
| Historical single-entry atomic source at `71af273d`, unchanged through `75cd57e0` | 954 | `68df6b719fdd073d21ab097e1148e0d2d7e6277b5045e3df0a0f37c81e25f4ca` |
| Historical two-write-site atomic source at `e9cd2441`, unchanged at test-only `21f38336` | 954 | `dcb3b6118e9929d0cda60cde9fc1df5518f315793d683fd16af4747d681bf0b0` |
| Current application source at `0b10515f`, unchanged at test-only `666ee77b` | 954 | `62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0` |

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
954 normalized working-tree Swift files matched the historical `c37d42ed...`
digest above, with **zero source mismatches**. The app-source Git diff again
contained exactly the eight recorded CI files, each complete file equaling
its exact scripted transformation; all nine patterns matched once. The
read-only comparison completed successfully and made no source or build changes.

For the historical `70da23bc` continuation, source identity was carried forward by
**explicit source equivalence**, not a second 954-file hash run. The local
`git diff e6662670 70da23bc` is empty for all `vreader/` application files,
`project.yml`, `vreader.xcodeproj/`, build scripts and workflows. Its only
changes are the six documentation files and two reviewed UI-test files above.
The Mac validation owner separately confirmed the same empty app/build-spec
diff after reconciliation and byte-identical contents for all eight local CI
rewrite files. Consequently the verified `c37d42ed...` application digest
describes that Mac snapshot. It is not the digest of the later atomic correction.

After the validation owner reconciled `71af273d`, the independent read-only
comparison at **2026-11-29T00:02:49.144556+00:00** verified Mac HEAD and tree
against that publication. Its committed source and all 954
normalized working-tree Swift files both produced **`68df6b719fdd...`**, with
**zero source mismatches**. Exactly the original eight CI files were locally
modified; their complete contents matched all nine scripted transformations.
`ZIPReader.swift` directly matched its published SHA-256
`5a63e503d60cca07f1b6d7e48687cf2dd1a03be680e2ee80c5b1752ebc3070f9`.
The atomic correction is not part of the normalization recipe and was not
reversed or excluded. The bounded read-only command exited successfully in
3.67 seconds; it changed no source, build state or simulator state.

Published-source equality at the test-only `1e1cbe933` checkpoint is carried
forward by its independently checked empty application diff from `71af273d`.
The actual normalized Mac comparison remains attributed to `71af273d`; no
second hash run is implied by this test-only mapping.

The `e9cd2441` correction changed application bytes, so the historical
`68df6b...` Mac equality was not carried forward. A separate independent
comparison at **2026-11-29T00:16:10.680232+00:00** verified the reconciled Mac
HEAD and tree against `e9cd2441`. Both the published and normalized Mac source
digests were **`dcb3b6118e9929d0cda60cde9fc1df5518f315793d683fd16af4747d681bf0b0`**
across 954 Swift files, with zero mismatches. The only modified app paths were
the same eight recorded CI files, whose complete contents matched all nine
scripted transformations. `ZIPReader.swift` matched the published SHA-256
`105d8d6e63ee314707d2a27a7f9e3ce65b2b30a38883b21cb65e80fcd4dec0a4`
directly; neither atomic-write correction was normalized away. The bounded
read-only command exited zero in 6.00 seconds and changed no source, build
state or simulator state.

That historical application digest carries forward to test-only `21f38336`
through its verified empty app/build-spec diff from `e9cd2441`. The direct
normalized Mac proof remains attributed to `e9cd2441`; no additional Mac
inspection or 954-file pass was performed for this test-only change.

The one-line accessibility correction at `0b10515f` changes application bytes,
so the `e9cd2441` Mac equality is not reused as proof for the new source.
The local comparison at **2026-11-29T00:57:57.112755+00:00** verified all 954
files against the published Git objects, with zero mismatches and the current
`62566b26...` digest above. After the validation owner reconciled `666ee77b`,
the separate bounded comparison at
**2026-11-29T00:59:21.251728+00:00** verified Mac HEAD
`666ee77be0bace35842e2fb3e0b9e62f3d4eefde`, tree
`b395b5a38174330004623d244f2ee5d0ef85162f` and application subtree
`fc2df4fe628d2afe19288c0669b582a8ecb6751b`. All 954 committed and normalized
Mac Swift files produced
**`62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0`**,
with zero mismatches. Exactly the original eight CI files were modified;
every complete transformed file matched the script and each of its nine
patterns matched once. The reader-container, ZIPReader and two durable test
SHA-256s matched their published values directly. Neither the new accessibility
modifier nor either atomic write was reversed or excluded. The read-only
Python audit took 0.425 seconds; its containing remote process completed with
exit zero in 3.05 seconds. It changed no source, build or simulator state.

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

The direct diff against the baseline contains **157 application paths**:
**155 presentation files**, including the explicit reader-container
accessibility exception, **one explicitly approved DEBUG fixture file**,
`vreader/App/TestSeeder.swift`, and **one production Services correctness
exception**, `vreader/Services/EPUB/ZIPReader.swift`. The latter differs from
the baseline by exactly two atomic-write lines documented below, one each in
`extractEntry` and `extractAll`.

| Boundary/check | Verified result |
| --- | --- |
| `vreader/Models/` | No changed files |
| `vreader/Services/` in the published source | Exactly one changed file: `EPUB/ZIPReader.swift`, with two atomic-publication write sites; every other Services file is unchanged |
| `vreader/ViewModels/` | No changed files |
| Application bootstrap, storage identity and migration code | Unchanged; only `App/TestSeeder.swift` differs under `App/` |
| AI production/semantic execution paths and other non-presentation feature code | No changed files |
| `ReaderContainerView.swift` | Explicit presentation-only exception: the baseline plus exactly one accessibility modifier on the existing engine-content Group; no state, routing, engine selection, lifecycle or callback changes |
| Other reader containers/engines, hosts, bridges, coordinators, routers, stores, mutators, notification/action helpers | Unchanged; the seven routing contracts below also compared byte for byte |
| Android and shared contracts | No changes under `android/` or `contracts/` |
| Unexpected files outside `Views/`, AI `UI/`, AI `Settings/`, and the two explicitly documented exceptions | None |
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
This modality/escape change alone did not resolve the subsequently measured
hit-target failure. The separately reviewed Group modifier and controlled
diagnostic below establish the later correction without changing menu actions.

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
The stronger existing chat scenario subsequently passed in completion 09 on
`e9cd2441`: the existing Dark theme was explicitly selected, compact guidance
was visible and hittable, and the real composer submitted to the existing
deterministic DEBUG provider and displayed its answer. Its fresh medium-sheet
capture supplies actual visual evidence for this correction.

### Observed native More-container type and test-only correction

In the same completion 09 run, the EPUB scenario reached the More menu but
failed at line 152 because it queried
`app.otherElements["readerMorePopover"]`. The exported accessibility tree
instead showed an **Alert** with that exact identifier and all six row
identifiers intact, consistent with the published modal accessibility trait.
The subsequent row hittability, uniqueness and Book details action assertions
had **not executed** after this failure; their success is not inferred from
the accessibility-tree observation.

Test-only `21f38336` queries
`app.alerts.matching(identifier: "readerMorePopover")`, retains the five-second
existence requirement and adds a requirement for exactly one matching modal
container. Every original row identifier, conditional translation row,
five-second row hittability requirement, uniqueness check, exact Book details
tap and eight-second ScrollView destination requirement remains unchanged.
The review verified the complete Smoke-test file SHA-256
`359c36a386b4ebbcb98ea249e65af9c180a3411cdfa4ee3885a4fa2f1ef085c9`.
No generic fallback query or application change was introduced. Completion
12 subsequently passed the exact Alert query and uniqueness checks, then
failed the original strict `readerMoreReadAloud` hittability assertion after
110.4 seconds. Its preceding loading, TOC, annotations dismissal, Display and
Search routes passed. This is an actual hit-target defect, not another typed
container-query mismatch.

### Scoped reader accessibility correction and controlled diagnostic 14b

The completion 12 screenshot showed all six rows fully visible. Baseline
diagnostic 13b on the unchanged `21f38336` app established six unique native
buttons with correct frames and enabled state, but all were nonhittable. The
modal Alert and backdrop were also nonhittable; the sibling EPUB reader was
hittable. An exact-ID native Book details tap nevertheless opened the real
ScrollView destination, despite the XCTest log reporting a computed hit point
of `{-1, -1}`. No physical touch interception was established by that result.

The approved one-factor candidate added only:

```swift
.accessibilityHidden(showMorePopover && isChromeVisible)
```

It applies to the existing engine-content Group, using the exact predicate
already controlling More's presentation. It does not remove/recreate the
reader, add an overlay, disable physical gestures, reorder the host stack,
change state or callbacks, or alter any menu row. Engine selection, parser
startup and all code outside that single modifier remain byte-identical to
the original VReader baseline.

Diagnostic 14 made all six row targets, the Alert and the backdrop hittable,
and made the underlying reader nonhittable. It stopped at a newly introduced
diagnostic assertion that the reader must cease to exist. That assertion was
not an original acceptance requirement. The normalized baseline/14
`debugDescription` snapshots were identical: 104 lines, including the same
29-line EPUB subtree and nine static-text entries. There is no evidence of
node or descendant removal.

[Apple defines `exists`](https://developer.apple.com/documentation/xcuiautomation/xcuielement/exists)
as UI-hierarchy membership and explicitly distinguishes it from hittability.
[The `isHittable` contract](https://developer.apple.com/documentation/xcuiautomation/xcuielement/ishittable)
concerns a computable hit point at the current location.
[The accessibility modifier](https://developer.apple.com/documentation/swiftui/view/accessibilityhidden(_:isenabled:))
does not promise destruction of the underlying native view. Diagnostic 14b
therefore corrected only that new, overly strong disappearance assumption to
the observed modal hit-state contract; it retained all original six strict
row checks and native action requirements. No raw-tree disappearance or
actual VoiceOver-navigation result is claimed.

Diagnostic **14b passed in 118.678 seconds**, with **zero failures and zero
skipped cases**, runner/watchdog exit zero, finishing at
**2026-11-29T00:53:21Z**. All six rows were unique, enabled and hittable;
native exact-ID Book details opened its actual ScrollView; native-grabber
dismissal restored the reader and chrome. Reopening More and tapping the
existing outside-card backdrop also dismissed More and restored the reader.
The exact candidate source was subsequently published at `0b10515f`.

Test-only `666ee77b` records the durable lifecycle checks. Independent
whole-file diff review verified pure insertions: **all 56 original Smoke
assertions remain, with nine added; all 16 original Support assertions remain,
with seven added**. Exact original row identifiers, conditional bilingual
rows, five-second strict hittability checks, uniqueness assertions, native
Book details action and actual ScrollView destination are unchanged.

| Reviewed durable test file | SHA-256 |
| --- | --- |
| `vreaderUITests/ReadrInterfaceSmokeTests.swift` | `c2be6a1fda0e51275e7cc6f582b4edd5cf12c22d20f7071418630b43777172a5` |
| `vreaderUITests/ReadrInterfaceTestSupport.swift` | `1fde5885825714166cf0a2b5a0ae6026884c6c86b535c3c2e7091aa123c4a26b` |

The durable case first requires the exact loaded EPUB reader to be hittable,
then uses bounded five-second public waits for its nonhittable modal state.
Both close paths require restored reader hittability and shared chrome.
The backdrop helper chooses the wider outside strip from the actual first-row
and backdrop frames, requires a positive gap, and verifies that the point is
inside the backdrop but outside the row. The row spans the card width, so
this is a legitimate outside-card dismissal, not a coordinate fallback for
an action. It does not impose an arbitrary minimum margin on narrow windows.
All waits are bounded and no sleep or retry loop was added. The final durable
tests still require execution in the complete acceptance run.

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

## Explicit production cache-publication exception

Real EPUB validation exposed a first-open failure displaying **"The book
could not be read."** The imported fixture and the final extracted container
XML/OPF matched their expected bytes. An ordinary no-seed relaunch and reopen
of the same file, modification time and cache subsequently reached readiness.
This is diagnostic evidence; it is not a substitute for the final cold-open
UI acceptance run.

The independent source review found two separate `EPUBParser` instances on
the initial-open path: the format reader and the eagerly built table of
contents. They use the same persistent cache. Each instance checks whether a
container/OPF file exists, while `ZIPReader.extractEntry` previously wrote
directly to that destination. Per-instance actor isolation does not serialize
different instances writing the same cache. The eager search preparation was
ruled out as an initial parser: it prepares the store/service/view model and
does not extract EPUB text at that stage. These parser, TOC, host and startup
paths are unchanged. The containing `ReaderContainerView` now has the single
accessibility-only presentation exception documented above; removing that
line restores the entire original file, including those startup paths.

The first approved correctness change, at `71af273d`, is exactly:

```diff
-        try entryData.write(to: dest)
+        try entryData.write(to: dest, options: .atomic)
```

[Apple documents atomic writing](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/atomic)
as completing an auxiliary file before replacing the destination. This makes
the completed entry available as one publication rather than exposing an
in-progress write. Path validation, decompression, directory creation, return
values, throwing behavior, cache keys, parser state and engine selection are
unchanged. At that checkpoint `extractAll` and `extractEntries` were unchanged.
After the separate bulk RED described below, `e9cd2441` applies the same option
to the existing per-entry write inside `extractAll`:

```diff
-                try entryData.write(to: dest)
+                try entryData.write(to: dest, options: .atomic)
```

The current complete file is exactly the baseline plus those two write-site
changes. `extractEntries(matching:)` remains byte-identical. These are atomic
individual-file publications, not a transaction covering an entire archive or
a repair for an already invalid cache. No prewarming, automatic retry, changed
fixture bytes or relaxed UI assertions were used to hide either failure.

### Separate compile failure, observed RED and single-entry GREEN

Two regressions were added to existing test files, with no new app hooks:

- `ZIPReaderTests.extractingEntryDoesNotTearAnExistingRead` reads a known old
  prefix, performs real `extractEntry` replacement, then reads the remaining
  suffix through the original open handle. It requires a complete original
  snapshot and separately verifies complete replacement bytes at the path.
  This controls the interleaving without sleeps or scheduler-dependent stress.
- `EPUBParserURLPrefixTests.concurrentColdOpenPreservesCompleteMetadataAndChapters`
  starts eight independent parsers against a unique, initially absent cache.
  Every parser must return the expected title, spine and both complete chapters.
  All participants reach the barrier before throwing work; each parser closes
  on success/error, and all children join before the unique cache is removed.

| Evidence checkpoint | Observed result |
| --- | --- |
| Test-only `b2c7c51f` | Test-target compilation failed because throwing file reads were nested in `#require` without the required inner `try`; no runtime RED result is attributed to this attempt |
| Test-only correction `98dff323` | Prefix/suffix reads were evaluated in local values before `#require`, preserving the exact interleaving and every assertion; the test target then compiled |
| Actual non-atomic RED run at `98dff323` | **15 tests across two suites: 14 passed, one failed, zero skipped**; the deterministic ZIP test failed its no-torn-read assertion at line 179 (`observed == oldContent`, both 4,096 bytes) |
| Eight-parser integration in that RED run | Passed in that execution; it is retained as integration coverage and is **not** described as the negative proof |
| Atomic `71af273d` targeted GREEN | **28 tests across five suites passed, zero failed and zero skipped**; the same deterministic held-reader test passed after exactly the one-line `extractEntry` production change |
| True cold-open 09 on `71af273d` | Zero matching cache directories before opening; the first open reached readiness without retry or error, and the independently reviewed screenshot shows readable chapter bodies and reader chrome |

The first source-only test review did not catch the macro compilation issue;
the Mac compiler result is authoritative and the failed attempt remains in
the evidence. The ZIP regression test SHA-256 at `98dff323` and `71af273d` is
`58106a81c73b9e54a9b24f3305b0b0b428a4c78c84e8fec3cfe5e6ad728752d9`.
The eight-parser test file SHA-256 at those revisions is
`61311756e401fe63734b54f9e11f442d8108f1ba5f0b9d4a31e2614dc45d8e7a`.

The GREEN suite counts were ZIPReader 8, URLPrefix 7, NavTOC 4, CoverIntegration
2 and PreExtractor 7. The validation owner retained the GREEN xcresult and
`per-suite-summary.json`; see [VALIDATION.md](VALIDATION.md) for the exact
artifact inventory.

The separate cold-open evidence is retained under
`final-validation/cold-epub-fixed-20261129-09`. It used an iPhone 17 Pro on
iOS 27.2, build `24B8117`, with system appearance Dark and no root color-scheme
override. `cold-cache-before-open.json` recorded `matching_cache_count: 0`.
The first settle reached readiness at **2026-11-29T00:06:20Z**, with exit zero
and no retry. The independently reviewed Paper-reader image shows Chapter
One and Chapter Two bodies, all reader chrome, and black status text on Paper.
`reader-paper-system-dark-cold.png` is 314,188 bytes, SHA-256
`67c4da902401e9de5a356436318b158b4019d8752d7d4db7aff60cbb74e40418`.
This proves the scoped first-open check, not the remaining full acceptance lanes.

### Active importer-to-bulk-extractor finding: separate RED and correction

A subsequent source review identified a second real writer. `BookImporter`
persists the new book and posts `.bookDidImport` before launching its detached
`EPUBPreExtractor.preExtract` task. The library observer refreshes on that
notification. `preExtract` calls `ZIPReader.extractAll`, whose writes remained
in place at `71af273d` and test-only `1e1cbe933`. An immediately opened imported
book could therefore overlap that bulk writer even though `extractEntry`
already published atomically.
The earlier metadata extractor reads ZIP entries into memory; it does not
pre-populate this sandbox cache. Importer and pre-extractor source are unchanged
from the original baseline. This is an evidenced production call path, not a
claim that the single-entry GREEN covers every writer.

Test-only `1e1cbe933` retains the original held-reader assertions in a shared
helper and adds `extractingAllDoesNotTearAnExistingRead`, which invokes real
`extractAll` with the same controlled read/extract/read interleaving. The
integration test now starts real `preExtract` as a ninth barrier participant
alongside eight independent parsers. All original metadata, spine and complete
chapter checks remain; the group also joins the pre-extractor before cache
cleanup. Its existing sentinel check may legitimately make `preExtract` return
early if a parser wins, so this integration is not guaranteed to exercise a bulk
write on every run. The new held-reader bulk case supplies the deterministic
negative-proof requirement.

The reviewed ZIP test SHA-256 is
`a21fbf0f8c10621556a691ec263f21b1393efea3a31e756585abb156cad443d0`;
the amended parser test SHA-256 is
`ab28a45b2af497a5ee27ae6f84bd883bd46674539c1955feda71e7101a5cb2fc`.
The actual bulk RED at `1e1cbe933` compiled and ran **16 tests: 15 passed,
one failed, zero skipped**. The sole failure was
`ZIPReaderTests.extractingAllDoesNotTearAnExistingRead`, at its shared helper's
line 194, `observed == oldContent`. The already-fixed individual-entry
regression passed. All seven parser-suite tests also passed, including the
integration with the ninth pre-extractor participant; that integration is not
claimed as the negative proof. The exact failed result is retained at
`final-validation/epub-bulk-atomic-regression-20261129-10/red/Regression.xcresult`.

Only after that observed RED, `e9cd2441` added the one atomic option inside
`extractAll`. It changed no tests or other app files. The fixed-version
five-suite GREEN then completed with **29/29 tests passed, zero failures and
zero skipped**, with build, runner and watchdog exit zero. The suite counts
were ZIPReader 9, URLPrefix 7, NavTOC 4, CoverIntegration 2 and PreExtractor 7.
Both deterministic held-reader extraction tests passed. This is a new observed
result on the two-write-site correction, distinct from the first correction's
historical 28-test pass.
`extractEntries(matching:)` has no caller in the searched app/test Swift
sources and remains unchanged.

### Final-source cold-open 11 and subsequent acceptance runs

A separate fresh-simulator run at **`e9cd2441`** is retained under
`final-validation/cold-epub-final-20261129-11`. It recorded zero matching cache
directories before the first open, system appearance Dark and no root
color-scheme override. The first settle succeeded at
**2026-11-29T00:20:36Z**, without retry; the extracted XML bytes and validity
matched expectations.

The new capture is 314,188 bytes with SHA-256
`67c4da902401e9de5a356436318b158b4019d8752d7d4db7aff60cbb74e40418`.
Its complete bytes match the independently reviewed cold-open 09 image,
showing readable chapter bodies, all chrome and black status text on Paper.
The visual-review record preserves the new `e9cd2441` capture provenance and
the explicit byte identity with the earlier image. Historical cold-open 09
continues to identify its original `71af273d` source.

With both extraction regressions GREEN and final-source cold-open 11 passed,
`completion-20261129-09` started acceptance on unchanged `e9cd2441`. Its
actual-Dark chat case passed; the EPUB case then stopped at the observed
Other/Alert container mismatch described above. The passed chat result is
preserved. The affected EPUB case in `completion-20261129-12`, on test-only
`21f38336` and the same application source, then exposed the strict More-row
hit-target failure described above. Controlled diagnostic 14b passed after
the one-line presentation correction now published at `0b10515f`. Final
acceptance resumes at test-only `666ee77b` on that corrected application.
The complete selection covers 484 unit cases across 40 suites,
16 iPhone/iPad UI cases, seven existing DEBUG fixture cases, four actual-file
format cases and Release/exclusion. Unexecuted or unfinished gates remain
pending; this selection is not an all-green completed result.

## CI compatibility note: eight files, nine exact rewrites

`scripts/ci-preview-compile-patches.py` describes the existing build-checkout
compatibility transformations. Each original pattern matched the published
source exactly once at `0b10515f`. The script itself is byte-identical to the
original baseline, with SHA-256
`48b517af334314c1db4009fa90e0ce2bcc1ed2166e3343e0277200e3230ac95e`.
The direct Mac inspection at `e6662670` matched the complete transformed
contents for all eight files, with **zero additional differences** inside those
files, independently repeating the historical `3715796e` result. The later
presentation corrections and ZIP atomic-write correction are outside these
eight files. The eight committed compatibility files and the script remain
unchanged at the current revision. The independent Mac comparison at
`e9cd2441` verified all eight complete transformed files, all nine patterns
and every remaining application file against the published bytes. The current
independent comparison at `666ee77b` repeated that complete check successfully
after the reader-container accessibility correction; this new correction is
outside the eight CI files and is included directly in the current digest.

These rewrites move the same default dependency construction into the
initializer/function body and apply the recorded main-actor annotations.
They are reported as temporary build-checkout changes, rather than silently
counted as unchanged source. The boundary table above describes committed
source: Models are unchanged, and Services has exactly the one published ZIP
correctness exception. The recorded build rewrites are additional temporary
build-input differences and do not remove that committed correction from the
audited source digest.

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
files. Those three temporary Services rewrites are distinct from the published
`ZIPReader.swift` exception. No arbitrary service or engine changes are
permitted or ignored by this normalization recipe.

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
hittability issue described above. The `2e51c462` modality/escape and compact-chat
corrections remain part of the current published source. The normalized Mac
comparison at the latest published/test revision `666ee77b` has passed with
the `0b10515f` app correction included. Controlled diagnostic 14b passed all
six strict row targets and both real action/dismissal restoration paths.
Complete runtime and visual acceptance remain separate pending gates; earlier
snapshot results and this single diagnostic do not establish their success.

Continuation 05 recorded two UI failures before the intended target checks:
chrome was absent after a reveal-helper toggle following Display dismissal,
and an annotations-content swipe left the native sheet open. The reviewed
`70da23bc` test-navigation changes address those observations while preserving
all prior assertions. Continuation 06 then showed intact top chrome and the
explicit EPUB parsing error, without rendered book content. It is recorded
as a document-load failure, **not** explained away as delayed footer readiness
or helper timing. The subsequent same-file warm-reopen diagnostic and observed
non-atomic RED regression are described above. The single-entry atomic GREEN
and true cold first-open check passed at historical `71af273d`. The production
bulk-writer regression then produced its own RED at `1e1cbe933`; the second
one-line correction at `e9cd2441` passed all 29 focused tests and final-source
cold-open 11. Completion 09 then passed the actual-Dark chat case and exposed
the test-only native More-container query mismatch. Completion 12 reached the
original strict row check and exposed the More hit-target defect. The single
reader-container accessibility modifier then passed controlled diagnostic
14b and is now published at `0b10515f`. None of these failures is hidden by
prewarming, retries, relaxed original action assertions or an earlier success.

The regression selection now contains **40 unit suites**, retaining the
original 38 and adding the ZIP and concurrent cold-open suites. Its complete
post-fix acceptance resumes in completion 15 at `666ee77b`, with application
source identical to `0b10515f` and the reviewed durable lifecycle checks.
The other acceptance lanes cover 16 UI cases across iPhone/iPad, the seven
existing fixture tests, four imported-file format checks, and the
Release/exclusion result. **No all-green runtime claim is made by this source
audit.** Runtime results, screenshots, build identities and artifact hashes
belong in [VALIDATION.md](VALIDATION.md).

## Adaptive window source and acceptance addendum

**Checkpoint state: source preservation, focused19, completed focused visual review, and durable harness checks passed. Final20 is IN PROGRESS on immutable source `b0e716dc`; its full Debug build and 484-case unit regression have passed. Remaining UI, fixture, format, and Release gates are pending.** This additive record supersedes earlier uses of “current” for application revision `666ee77` without changing any historical source comparison, RED/GREEN result, failed diagnostic, or acceptance result. The earlier 511-case matrix remains evidence for its recorded application source.

### 1. Current identity and independent Mac comparison

| Item | Verified value |
|---|---|
| Application change | `2c0c1fa7b9cfa8f5be722decde680e4144838299` |
| Audited source/test checkpoint | `5417477156b00b5bf233416ffccd110c30bf8889` |
| Audited root tree | `d735336ebefedbe9f25ce51eb0bd31a618a17a8e` |
| Harness-only successor | `b0e716dc214bda680f6053f7c312896ba7784250` |
| Harness successor root tree | `9fc256872af0169250aba9ff8b2621258ca44f1e` |
| Published visual/documentation checkpoint | `0088a07cb8a7a4a02d636582b7d08607b6bb756f` |
| Application subtree at all three checkpoints | `578ad30e414e93834edef96cd359264df8455aa9` |
| Independent comparison time | `2026-11-29T02:42:43.824421+00:00` |
| Tracked application Swift files | **954** |
| Published and normalized Mac SHA256 | `ce0694bfa03307d782e249070ea6f749823638868475d4f801ee432280fa1eb4` |
| Normalized mismatches | **0** |
| Exact compatibility normalization | **8 complete files, 9 uniquely matched patterns** |

The independent comparison read the committed application blobs and the stable Mac checkout. Each of the eight established compatibility files first had to match the complete result of the published compiler-patch script. Only its uniquely matched replacements were reversed in memory. No other application bytes were normalized. Both sorted streams were hashed as path, NUL, contents, NUL. The unchanged compatibility script has SHA256 `48b517af334314c1db4009fa90e0ce2bcc1ed2166e3343e0277200e3230ac95e`.

The single comparison performed no source writes, Git mutation, build action, or simulator action. It also verified the exact new three-file application hashes, current SmokeTests, unchanged TestSupport, ReaderContainer accessibility correction, and ZIPReader atomic-write correction.

The source audit then independently compared the published `541747` and `b0e716dc` root trees. **Only the scripts subtree changed.** Application, UI tests, unit tests, project, package lock, workflows, and documentation subtrees were identical. Consequently, the application digest carries forward to the harness-only successor without repeating the Mac source read. The subsequent `0088a07c` checkpoint changes only the documentation subtree and publishes the catalog, preservation, and window-evidence records; its application subtree is independently confirmed identical as well.

The changed-application classification remains **157 paths: 155 presentation paths, DEBUG TestSeeder, and the ZIPReader infrastructure exception**. The three new changes are within already counted presentation files. ReaderContainer retains its documented presentation-only modal accessibility modifier. The DEBUG reset correction and the two active ZIPReader atomic writes remain explicit exceptions; they have not disappeared from the preservation accounting. Committed models and remaining services retain their previously audited boundary. The eight local compiler-compatibility transformations remain separate build differences and must not be described as byte-identical working Services files.

### 2. Three-file adaptive bar source review

| Existing presentation file | Current SHA256 |
|---|---|
| `vreader/Views/Shared/ReadrDesign.swift` | `0b477803a299e856206ab11e4893311b4a2d7f20d43258b4c32bb8883570cad4` |
| `vreader/Views/Reader/ReaderTopChrome.swift` | `679b7afce8eca0b50f1aa3bcd997a80a921e5f297bdfa9e67e3c5cccfb90b97a` |
| `vreader/Views/Library/LibraryNavBar.swift` | `127cd8bb73c34f591e3af23a101b02600ba5c1c258c23a6c47f23d00aa821f7d` |

The shared `ReadrWindowBarInsets` and `ReadrWindowBarProbe` measure the bar's own attached UIKit window and local horizontal margins. The transparent, noninteractive probe occupies the full available width outside the bar's padding and is excluded from accessibility. On supported iOS/iPadOS targets it uses `edgeInsets(for: .margins(cornerAdaptation: .horizontal))`; Mac Catalyst uses the separate layout-margin fallback.

Each physical side uses the larger of the existing base padding and its measured inset once. Physical left/right are mapped to SwiftUI leading/trailing according to layout direction. Window attachment, safe-area, margin, and layout callbacks request measurement. Coalesced asynchronous main-queue delivery publishes the latest value only for the currently attached window, with weak references and window-identity guards against stale delivery.

ReaderTopChrome observes the attached window's current top safe area for its existing filler, with the existing resolver retained only as the initial fallback. LibraryNavBar uses the horizontal measurements without adding a second top filler. Existing action builders, identifiers, option gates, and callbacks in both bars are preserved; the original ReadrDesign prefix is unchanged.

No change was made to the global ReaderSafeAreaResolver, ReaderContainer layout, mounted reading engine, engine coordinates, view-controller safe areas, scene delegate, windowing policy, models, storage, or declared dependencies. No device-specific status-bar height was introduced.

The source review used public Apple APIs and guidance:

- [UIView.edgeInsets(for:)](https://developer.apple.com/documentation/uikit/uiview/edgeinsets(for:))
- [UIView.LayoutRegion.margins(cornerAdaptation:)](https://developer.apple.com/documentation/uikit/uiview/layoutregion/margins(corneradaptation:))
- [UIView.safeAreaInsetsDidChange()](https://developer.apple.com/documentation/uikit/uiview/safeareainsetsdidchange())
- [UIView.layoutMarginsDidChange()](https://developer.apple.com/documentation/uikit/uiview/layoutmarginsdidchange())
- [WWDC25: Make your UIKit app more flexible](https://developer.apple.com/videos/play/wwdc2025/282/), including horizontal margin adaptation to system window controls.

The independently reviewed source was then compiled in the successful focused19 Debug build. Targeted runtime and visual observations are recorded in section 5; the broader current-source acceptance is still a separate gate.

### 3. Original test preservation and explicit native-sheet predicate correction

The test-only checkpoint changes the appended `ReadrInterfaceWindowTests` class in `vreaderUITests/ReadrInterfaceSmokeTests.swift`. The original **17,914-byte prefix and all 65 original assertion sites** remain byte-identical to `666ee77`.

| Test content | Identity |
|---|---|
| Original prefix SHA256 | `c2be6a1fda0e51275e7cc6f582b4edd5cf12c22d20f7071418630b43777172a5` |
| Current complete Smoke file | **44,037 bytes**, SHA256 `13f24bb48f5cc2811e63e0123b9963c1cfb6e74c8816e6bfdd12e6a90a2c5d04` |
| Current supplemental suffix | **26,123 bytes**, SHA256 `0de6c7c56c4b5f320b013f3450a5dbcb1b6a1c842f1d6fd3b4e63b30f7b9377e` |
| Unchanged TestSupport SHA256 | `1fde5885825714166cf0a2b5a0ae6026884c6c86b535c3c2e7091aa123c4a26b` |

The supplemental class now contains 88 assertion opening sites rather than 60. Fifty-nine earlier opening lines remain verbatim; the earlier Display Close readiness predicate/message is intentionally corrected. Counts document inventory, not semantic equivalence of every supplemental predicate.

**Four native-sheet uses of the new screen-frame 44-point helper were replaced:** wide Settings Stats, narrow Settings Stats, narrow Settings Done, and Display Close. All original-prefix assertions and all existing 44-point checks for application bars, sidebar controls, reader controls, and More rows remain. The native-sheet controls' app-authored minimum 44-by-44 layout frames remain unchanged.

The replacement requires a nonempty exact ID, one matching native button, enabled and hittable state, and a nonempty frame wholly inside the actual application window. Close/Done must then be tapped natively and produce the expected sheet disappearance or destination. Display Close retains bounded readiness and before/after geometry capture. It no longer treats a native sheet's transformed screen-frame dimensions as its unscaled app-authored target dimensions.

This is an explicit correction to a newly introduced test assumption. It is not a claim that the former absolute screen-coordinate threshold was retained, and it does not relabel focused17 or18 as passes. Apple's [XCUIElementAttributes.frame](https://developer.apple.com/documentation/xcuiautomation/xcuielementattributes/frame) reports screen coordinates; [isHittable](https://developer.apple.com/documentation/xcuiautomation/xcuielement/ishittable) reports whether a hit point can be computed. The measured ratios below support native sheet scaling; that explanation is an inference from observed dimensions.

### 4. Failed diagnostics retained as failed diagnostics

| Run | Source | Actual result | Recorded failure |
|---|---|---|---|
| Focused17 | `65953eb080da4912ca05372a8070a9e9cc9c74a9` | **0 passed / 1 failed** | Display Close screen-frame height 42.1226666667 failed the new absolute44 check. |
| Focused18 | `48eb61e109b72ffc5bce4a9c95daf6b831dccb16` | **0 passed / 1 failed / 0 skipped** | Display Close remained 42.7692307692 square after the full 5.310716-second bounded wait. |

Focused17's native gesture produced app frame `(403, 0, 375, 800)`; a native sheet was 359 points wide. The ratio `42.1226666667 / 44` matches `359 / 375`. The original pointer endpoint crossed the wide window's center, and the system centered/clamped the result. The revised gesture therefore targeted an observed 500–700-point window rather than assuming a fixed left edge.

Focused18 produced app frame `(304, 0, 572, 800.5)`. Display was `(312, 389.5944056, 556, 402.9055944)`; Close was `(807.7342657, 397.3706294, 42.7692307692, 42.7692307692)` both before and after the wait. The ratio `42.7692307692 / 44` matches `556 / 572`, while the underlying reader Back remained 44 by 44. This was stable proportional geometry, not evidence of a still-running animation.

Both runs had already exercised genuine window resizing and earlier library/reader/More routes before stopping. Neither run completed the narrow-window acceptance, and unreached later actions receive no pass credit.

A separate real presentation defect was recorded in18: restored wide top controls remained at y=0 at elapsed 1.5547, 2.4418, and 3.3826 seconds. All three captures were byte-identical while document position remained unchanged. Unobscured minimum-window captures also showed native controls occupying the reader Back area and partly covering library Settings. Those findings motivated the three-file application correction.

The small running chapter label under visible chrome remains a separately audited baseline overlay behavior. It must not be conflated with persistent status-bar overlap or native-control obstruction. The supplemental case now records a rendered chapter and requires its position to remain unchanged while restored top-row frames return to their pre-hide positions.

### 5. Actual focused19 and visual verification

**Focused19 passed: 1 case, 0 failures, 0 skips.** It used `5417477156b00b5bf233416ffccd110c30bf8889` and application subtree `578ad30e414e93834edef96cd359264df8455aa9`. The case took **399.897 seconds**. The result bundle records completion at **2026-11-29T02:57:15.397Z**; the runner completed at **2026-11-29T02:57:18Z**. Debug build, test, runner, and watchdog exit codes were all 0.

Exact selector:

`vreaderUITests/ReadrInterfaceWindowTests/testNativeNarrowWindowRetainsLibraryReaderSettingsAndState`

The case used the existing launch/fixture helper only before its wide baseline. All subsequent native resizing and navigation retained the same app session, fixture identity, list mode, Date Added selection, and landscape orientation. There was no post-baseline restart, reseed, or application geometry injection.

Its executed assertions covered the real chapter and unchanged document position through chrome hide/show; restored top-row frames; an actual 500–700-point native window; sidebar collapse; seven library toolbar controls; reader/More/BookDetails/Display/Settings/Replacement Rules routes; widening and retained state; a second native resize below 500 points; actual minimum-window Settings and reader Back destinations; and final widening.

The sole Mac owner produced the runtime results. Root directly inspected five key originals. The completed independent design review inspected **16 stable originals** selected from **27 preserved captures**. All 27 originals passed the recorded byte-count, SHA256, PNG signature, dimensions, and orientation checks; the remaining **11 captures are explicitly classified as transition or redundant observations**, not omitted failures. The complete selection, exclusions, capture identities, source pins, and geometry are published in [WINDOW_ACCEPTANCE_2026-11-29.json](WINDOW_ACCEPTANCE_2026-11-29.json) at `0088a07c`. Reported observations agree:

- Native window controls no longer cover the relevant library/reader actions at the actual 572- and 375-point widths.
- Restored top controls are at y=32 on this observed device; that value is runtime evidence, not an app constant.
- The actual main heading remained `(16, 119, 190, 40)` across the tested hide/show cycle.
- The initial visible capture and all four restored captures are byte-identical, SHA256 `1dfbde33bd8d30d4e32b58dfe4b8a384b2dc4ba16429076d18e6653f26e85965`; the complete capture identities remain in the published window record.
- The final window returned to 1180 by 820 with the sidebar and retained library state restored.

Scoped evidence identities supplied by the run owner and inspected by root:

| Evidence | Bytes | SHA256 |
|---|---:|---|
| `window19-safe-artifacts.json` | 22,757 | `7344f28949904653c85986917257e618ba29e4872dadbed55e5972c8f44cf1c3` |
| Settled geometry record | 2,984 | `eca602b579ef6252a90dcf466139298053e8e084cd7b40d94acc4db7e314e160` |

This source-audit agent did not perform another Mac read or simulator action to obtain those runtime results. Its independent work was the source/digest check and public-repository comparison; runtime and direct-image provenance are identified separately above.

### 6. Durable iPad-only harness verification

Commit `b0e716dc214bda680f6053f7c312896ba7784250`, parent `541747`, changes only `scripts/readr-ui-validate.sh`: **+27/−1**, mode **100644 retained**, **8,574 bytes**, SHA256 `96f59ee29c317540cd018cd2c056ef6047860f80230cc0b351569af626005a5e`.

Independent reconstruction from the parent script using only the two approved additions matched the published bytes exactly. Build targets include the new window class. Its exact case runs only in the iPad lane after restoring and verifying the large content-size category, with a 1200-second watchdog and separate log/result/attachment paths.

A nonzero test result remains a lane failure. Prior lane failures are not reset by a subsequent window pass. Both the class-suite pass line and exact case pass line are mandatory, so an empty, skipped, missing, or nonpassing case cannot yield a zero-test green. The actual focused19 pass-line spelling matches those guards. Existing UI groups and unit-suite targets are retained.

The Mac owner confirmed successful `bash -n` after exact reconciliation, with the same script hash. The app/test/project/lock bytes are unchanged by this harness commit.

### 7. Final20 checkpoint and remaining acceptance ledger

The sole Mac owner launched final20 **once at 2026-11-29T03:09:50.627246Z** on immutable `b0e716dc214bda680f6053f7c312896ba7784250`. At the checkpoint reported at **03:11:43Z**, the current full Debug build had passed and the official unit result bundle contained **484 passed, 0 failed, 0 skipped across 40 selected suites**. The six standard iPhone UI cases had begun; no full-matrix or Release result is inferred from that partial progress. Later documentation commits do not change the source pinned by the active run.

| Gate | Current recorded state |
|---|---|
| Independent 954-file source comparison and protected-boundary review | **PASS**, current app `578ad30…` / digest `ce0694…`. |
| Current Debug compilation | **PASS**, focused19 and final20 builds. |
| Genuine narrow/minimum/wide window case | **PASS**, focused19, 1 passed / 0 failed / 0 skipped. |
| Targeted status-bar/window-control visual review | **PASS**, current-source original captures, with baseline running-label qualification retained. |
| Durable iPad-only selector, guard review, and shell syntax | **PASS**, b0e716dc. |
| Full existing iPhone/iPad UI matrix on the new app | **PENDING final20**; 16 existing cases. |
| Selected unit regression | **PASS final20**; 484 passed / 0 failed / 0 skipped across 40 selected suites, completed 03:11:43Z. This is not the entire repository inventory. |
| DEBUG fixture regression | **PENDING final20**; 7 cases. |
| Actual TXT/MD/PDF/AZW3 file cases | **PENDING final20**; 4 cases; preserve any allowed settling-retry disclosure. |
| Supplemental window case in the complete current harness | **PENDING final20**; focused19 is separately passed, not counted twice. |
| Full unsigned Release and DEBUG-exclusion gate | **PENDING final20**. |
| Current IPA byte/hash/source/build identity and verified delivery | **PENDING**; earlier IPA bytes remain historical. |
| Final consolidated safe matrix and documentation cross-reference | **PENDING**; use actual per-bundle counts and identities. |

If every required final20 case passes, the expected total is **512**: 16 existing UI cases, 1 supplemental window case, 484 unit cases, 7 DEBUG fixture cases, and 4 actual-format cases. This is a planned total, not a current result. Historical 511, failed diagnostics, and separate focused19 must not be added again.

The immutable [earlier 511-case matrix](ACCEPTANCE_MATRIX_2026-11-29.json), first published at `12f89990f8fbb77d13ae76dd45a8ba6d6ab977d9`, remains valid for its recorded app/test revision. Its digest `62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0` is historical. Read this addendum alongside [VALIDATION.md](VALIDATION.md); the completed final20 matrix will be linked once it exists.

The source identifier inventory demonstrates preserved literals and routing structure, not universal runtime identifier uniqueness. Sidebar footer identifier inheritance remains recorded; the focused case uses observed unique native labels within the sidebar column and follows real AI/Settings destinations.

Actual same-session window resizing is now verified at the reported widths. It does not establish every narrow RTL combination or every iPad geometry. Simulator/source evidence does not establish physical-device installation, VoiceOver runtime, all live provider backends, or the entire repository test suite. An unsigned IPA is not a signed or installed app.

**Final full-runtime/Release sign-off: IN PROGRESS.** Current Debug and selected unit gates are passed; remaining required gates and current IPA are pending. Update this ledger only from actual completed evidence; preserve every historical failure and source identity.

## Completed final acceptance

**The required implementation, selected runtime acceptance, source-preservation review, documented visual review, and current unsigned Release/package gates are complete.** Final20 ran once from **2026-11-29T03:09:50.627246Z** to **2026-11-29T03:50:14.726418Z** on immutable source `b0e716dc214bda680f6053f7c312896ba7784250`.

The independent closeout review read the published [FINAL_ACCEPTANCE_2026-11-29.json](FINAL_ACCEPTANCE_2026-11-29.json), **43,131 bytes**, SHA256 `d702a1d733ce8c92646d9a25e7aef3a1ea821fcd85eddc8d7924ef296f73b380`. It independently summed all **13 unique official result-bundle records** to **512 passed, 0 failed, 0 skipped**, checked every bundle's total against its component counts, and verified that all **eight recorded execution exits are zero**. These are completed results, not a planned selection.

### Final source identity and preservation

| Item | Completed evidence |
|---|---|
| Compiled/tested commit | `b0e716dc214bda680f6053f7c312896ba7784250` |
| Compiled/tested root tree | `9fc256872af0169250aba9ff8b2621258ca44f1e` |
| Application subtree | `578ad30e414e93834edef96cd359264df8455aa9` |
| Application Swift files | **954** |
| Normalized application SHA256 | `ce0694bfa03307d782e249070ea6f749823638868475d4f801ee432280fa1eb4` |
| Independent Mac comparison | `2026-11-29T02:42:43.824421+00:00`, zero mismatches |
| Published final evidence checkpoint reviewed | `593088fdc8b55ae693c103638484bc8f28c3e37c` |
| Evidence checkpoint root tree | `833d80e3e67b6281beee98a40357f50bf52dc632` |

The full source comparison remains the one performed at `541747`, using the documented exact eight-file/nine-pattern compiler normalization. The harness-only successor `b0e716dc` has the same application subtree. Independent comparison of tested `b0e716dc` with evidence checkpoint `593088fd` found **26 unchanged root entries**; only `README.md` and `docs` differ. Application, UI and unit tests, project, lock, scripts, and workflows therefore retain the tested identities. Documentation commits do not replace the source actually executed.

The existing **157-path** classification is unchanged: **155 presentation paths, one DEBUG TestSeeder correction, and one ZIPReader Services exception containing two atomic-write changes**. The three-file adaptive bar correction, ReaderContainer's single modal-accessibility modifier, original action/binding contracts, and temporary compiler adapter remain explicitly documented above. No new engine or application-source change was made for this closeout.

### Final runtime ledger

| Gate | Passed | Failed | Skipped |
|---|---:|---:|---:|
| Selected unit regression, 40 suites | 484 | 0 | 0 |
| Existing DEBUG fixture regressions | 7 | 0 | 0 |
| iPhone interface cases | 8 | 0 | 0 |
| iPad interface cases | 8 | 0 | 0 |
| Native iPad window case | 1 | 0 | 0 |
| Actual TXT, Markdown, PDF, and native Kindle cases | 4 | 0 | 0 |
| **Final20 total** | **512** | **0** | **0** |

The published validation script's subtotal is **501** cases. The once-only two-suite fixture invocation adds **7**, and the actual-format lane adds **4**. The validation script exited zero at `2026-11-29T03:37:15Z`; the final20 native-window method passed in **423.199 seconds**. Runner, watchdog, published validation, fixture lifecycle, formats, Release, simulator Debug build, and Release DEBUG-exclusion exits are all zero.

Historical final15/511, separate focused19/1, and overlapping focused ZIP/29 results are **not added** to these counts. Failed17/18 remain failed diagnostics. The four native-sheet screen-coordinate predicate corrections remain explicit; neither their former predicates nor their failure outcomes have been rewritten. The original 65-assertion prefix and authored 44-point target preservation retain the evidence recorded above.

### Fresh final20 window and visual evidence

The final aggregate includes fresh current-source AX geometry for **572-point, 375-point, and restored 1180-point** windows. In the minimum window, Settings is `[469, 42, 44, 44]` and reader Back is `[469, 32, 44, 44]`. This independent closeout review compared the aggregate's loaded-visible and restored-settled arrays: all four top controls and the real chapter heading match **exactly**. Wide Back is `[14, 32, 62, 44]`; the main heading is `[16, 119, 190, 40]`.

The scoped geometry record is **7,601 bytes**, SHA256 `f5c9c9546b1fd9eade6eb2917621950cab14d1ddeaf0ea4db2a61f5074fd080f`. The native window changes are actual same-session system resizing, with retained book/list/sort state and native destinations. The small running chapter divider retains its separately documented baseline overlap under visible floating chrome; hiding chrome exposes it. That qualification is not a remaining status-bar or system-control obstruction.

The completed [visual review](VISUAL_REVIEW_2026-11-29.md) is **43,362 bytes**, SHA256 `1dd2f844048298c47f14ff7ec3bb1e76d45f14dc624764dac01c77f23e16d04b`. Its primary selection contains **76 fresh final20 originals**: 28 iPhone, 28 iPad standard/trait, 16 stable native-window, and four format captures. Twenty-five were directly inspected; 51 carry an earlier visual judgment only after exact byte/SHA equality and fresh capture/source provenance were verified. Root separately inspected priority originals. The audit agent reviewed that published provenance and geometry; it does not claim to have personally viewed every image or rerun a simulator.

The **79-entry offline gallery** contains those 76 originals and its metadata/index files. Its filename is `VReader-Readr-Interface-2026-11-29.zip`, **44,117,886 bytes**, SHA256 `eaaca6c6cbfadae6784911ad37796f8f8b985adb4c707617d7bb98822d5d0539`. All entries passed the recorded byte/hash roundtrip checks. Controlled19 and historical666 captures remain separate and are not substituted into the primary gallery.

### Current inspected unsigned Release package

| Field | Actual value |
|---|---|
| Filename | `vreader-readr-interface-ios27-unsigned.ipa` |
| Bytes | **36,230,879** |
| SHA256 | `2e5c3893dc9da3492d292f7b37b160b616f01589fdbe3601ea238b53f28ede97` |
| Bundle identifier | `com.vreader.app` |
| Version / build | `3.67.7 / 1049` |
| Minimum OS | `27.0` |
| Architecture / device families | `arm64`; iPhone and iPad |
| SDK / toolchain | `iphoneos27.0`; Xcode 27.0 / `27A266a` |
| Signing | Unsigned, `CODE_SIGNING_ALLOWED=NO` |
| Full Release build / DEBUG exclusion | **Passed; both exit 0** |
| ZIP integrity / payload entries | **Passed; 111 unique entries** |
| Dependency lock | **30 unique pins, 8 direct declarations; unchanged** |
| Lock SHA256 | `2fcd5cc0c0fb524884f34196c6dad3b11feefd772ebe0819cf3b248edb46a7f0` |

These values were independently read from the final aggregate, including the complete 111-entry payload inventory and 30-pin identity list. The old source666 package, SHA256 `0f42c4bd8a1ed13ad328ab7eb888933316e3297e38ea1120b750fa8bab229286`, remains preserved history and is not the current deliverable.

The [validation record](VALIDATION.md) records matching Mac-to-Windows staging and verified promotion of the new package at `2026-11-29T03:54:11.6148553Z`. The IPA and offline gallery are separately handed over; private expiring download URLs are not written into Git. Optional screenshot publication to GitHub was stopped by automatic approval review. No image commit/reference or alternate image-upload route is part of this closeout.

### Independent reproduction and documentation review

The reviewed [runbook](README.md#reproduce-verification-and-the-device-build) now composes the actual sequence: published validation, the separate once-only seven-fixture invocation, actual formats, and complete unsigned Release packaging.

Its fixture selectors match the published definitions: `vreaderTests/TestSeederAZW3FixtureTests` has four cases and `vreaderTests/TestSeederMDMultiPageTests` has three. The runbook requires an explicitly owned ready simulator and fresh result directory, reuses the correct Debug build/SourcePackages, and sets `Debug`, testability, active architecture, and `test-without-building` explicitly. It checks the official JSON summary for **7 passed, 0 failed, 0 skipped, total 7**, so a wrapper success line alone cannot credit an empty run. The two selected suites are not represented as every TestSeeder suite.

The independent review found **no material mismatch** between the current runbook, current validation overview, and final aggregate. Remaining pending/in-progress statements in the validation record are within explicitly marked historical sections. This document's earlier interim notice and ledger likewise retain their historical meaning; this completed ledger is authoritative for the current status.

### History and scope retained

The original **52,292-byte** audit history remains recoverable byte for byte with SHA256 `619b98739d58d70d25120535ab6cec7eb45a0385383881ff417f455e3ed0c117`. The `1e989ca` interim checkpoint remains in Git at **72,433 bytes**, SHA256 `eb600c28ab0c8d671e7915e9c230ca2d0accf88984e6bdb0fc2c17a6ef995b0a`. The current notice is updated and this completed ledger is appended; historical source assertions, RED/GREEN evidence, failed17/18, focused19, and the native-sheet coordinate qualification are preserved.

Acceptance covers the selected suites, reported simulator traits, fixture formats, native routes, and observed window geometries. It is not every repository test or every narrow RTL/window combination. The native Kindle fixture contains MOBI data rather than a separate KF8 sample; the format script's bounded settling attempts remain disclosed. The cold EPUB no-cache/no-retry proof remains its separately recorded evidence. Live third-party services, local MLX inference, Hebrew OCR recognition, manual VoiceOver traversal, signing, and physical-device installation are not established by these simulator results. Source identifier preservation is not a claim of universal runtime identifier uniqueness.

**Current engineering and documented visual acceptance: complete. Current unsigned IPA and offline gallery: verified and ready for the separate handoff.**
