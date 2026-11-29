# Source preservation audit — 29 November 2026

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
