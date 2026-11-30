# Readr living master — execution and evidence ledger

The requested source is Readr `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`.
The recovered starting candidate was `70f476f72257b79f617597d1b8ec46669c109248`.
The latest successful candidate build recorded here is private Windows source
`6f3183f071c36cd660b963c56042ffd6782a99af`; its regression gate was incomplete.
Later native attempts through `751379b9b5721a207de825644730c63910e5cde0`
stopped at compilation. The source corrections and additional gates below
remain pending native verification. The final accepted source and IPA are not
established yet.
The Asana master is `1221011945572467` in project `1219716832130149`.
This is an execution ledger, not an acceptance declaration. The living master
stays open; all 14 children remain open, and a child closes only after its own
evidence is attached. No new private IPA, TestFlight delivery or physical-device
acceptance is claimed.

## Source ownership and delivery

The private Windows worktree is
`C:\Users\DAVID\Code\vreader-readr-master-20261130`, on
`chatgpt/readr-master-20261130`. Its first corrective commit is
`242f12e033390574b09947dc02bd1662ae11729e` (bilingual accessibility containment).
The original checkout is preserved. A local source subset is used for isolated
editing and independent review; its synthetic commit IDs are **not** app build
identities. Patches are committed in the complete Windows repository and exact
incremental Git bundles are verified before transfer to the Mac.

One native owner controls the Scaleway Mac checkout, cached Xcode builds,
simulators, test bundles, screenshots and private IPA packaging. Existing
Xcode 27 compiler compatibility adapters are inventoried separately from the
product source. Do not combine their diffs with an unexplained source identity.
No public push, merge, App Store or TestFlight delivery is authorized here.

## Audited implementation sequence

The independent requirements audit accepted this sequence, subject to the
dependency and preservation rules below:

| Wave | Asana work | Implementation and gate |
| --- | --- | --- |
| 0 | UI-00 | Repair duplicate bilingual root accessibility ID. Build and run the unchanged strict three-case focused UI gate. Preserve old failure evidence. Private IPA after the gate. |
| 1 | UI-PDF-01/02, UI-SEL-01/02 | Native PDF page indicator, optional original metrics, live 116 pt PDFThumbnailView, common create/edit annotation menu, race-safe actions and real format adapters. Focused PDFKit/unit/UI evidence plus a private candidate. |
| 2 | UI-PDF-03/04 | Freeze the PDF page ↔ extracted UTF-16 mapping before implementing Reading View. Use the same live unlocked PDF document for outline/search. Preserve FTS paging and exact transient match selection. Validate scanned, locked, mixed and large documents. |
| 3 | UI-READER-01, UI-SHELL-01, UI-SETTINGS-01 | Complete only measured/source-proven residual differences. Preserve all existing actions, five themes, provider drafts and stable navigation. Compare identical fixtures and states. |
| 4 | UI-READING-02, UI-LISTEN-01 | Use existing reflowable engines for facing pages, preserving source positions and selection. Extend the original listening service/bar with truthful provider capabilities and lifecycle controls. |
| 5 | UI-AI-01 | A separate Hanlin/ArticleStudio adapter assessment and migration plan. Do not replace the current AI stack. Record capability, permission, tool, citation, rich-text/export and rollback gates. |
| Every wave | UI-QA-01 | Record exact source/adapter/build/product hashes, tests, screenshots and limitations. Run the full final regression matrix on the final candidate, not on a historical build. |

Root owns shared ReaderContainer, toolbar/Appearance, project settings and
documentation. The annotation owner owns selection/highlight routing and
listening internals; the PDF owner owns native PDF adapters and mapping. The
native owner alone builds or drives the simulators. Authors do not approve
their own implementation audits.

## Required preservation and acceptance

- Keep `com.vreader.app`, SwiftData migrations, fingerprints, locators, source
  files and native Readium/Foliate/TextKit/PDFKit engines.
- Keep HebrewBooks, OPDS, Legado, catalog transient-save/cleanup, collections,
  custom covers, AI/MCP/OAuth consent, OCR, bilingual, WebDAV and permissions.
- UI must retain all old actions and stable accessibility identifiers; a changed
  interaction path is exercised explicitly. Do not replace exact assertions
  with ambiguous first matches or suppress failing checks.
- Preserve exact Unicode selected text, per-page PDF geometry, note drafts and
  async ownership. Newer selections must invalidate outgoing mutations and
  queued share/reader actions. Do not invent CFI/PDF character offsets.
- Use public Apple APIs and preserve the MIT reference attribution.
- Verify actual narrow/wide iPad resizing, phone/tablet, RTL/LTR,
  portrait/landscape, Dynamic Type, keyboard and accessibility targets.
- The existing final acceptance matrix comprises 484 unit invocations,
  7 fixtures, 14 UI checks on each of phone/tablet, one real narrow-iPad check
  and four formats (524 total across 19 bundles), plus new focused coverage.
  Counts must be reconciled with the actual final test inventory.
- Screenshots compare the same content and state. Existing 35 originals are
  preserved, but their different books cannot prove pixel parity.
- Retain original xcresults/screenshots, package locks and IPA SHA-256. An
  unsigned IPA or untested physical device must be described as such.

## Recovered evidence and current status — 30 November

`70f476f` built successfully but the focused UI suite passed only two of three
cases: EPUB Contents→Search and TXT contents/search retained content; the More
route reached Book Details but bilingual setup exposed three elements with
one root ID. Full regression/release did not run after that failure. Older
512-pass results and the `f11434d` IPA are historical, not current acceptance.

The first `242f12e` build attempt stopped during SDK module emission because
the Mac filesystem filled. No tests ran in that attempt. Only reproducible,
task-owned comparison caches were retired after verifying retained IPA hashes.
The later cached build of `242f12e` passed. Its unchanged strict UI gate passed
all three methods with zero failures/skips and 54 PNG attachments, using a fresh
task-owned app container before each case. The TXT route includes three
same-process 90,151-character rendering witnesses. Earlier failures and their
app-container identities are preserved; state contamination has **not** been
proved as the cause of the earlier More failure.

| Actual private source | Native outcome | Evidence boundary |
| --- | --- | --- |
| `242f12e033390574b09947dc02bd1662ae11729e` | Cached build passed; unchanged three-case UI gate 3/3 passed | `master-wave0-242f12e-20261130/fresh-fixture-routes/focused-summary.json`; EPUB TOC, TXT panels and EPUB More; 54 PNGs. This does not accept later feature additions. |
| `6f802f8b0faa0cd121ce66c2e2164d791026156b` | Build failed before tests | SwiftUI PDF container expression exceeded the compiler budget; the exact modifier order was split into bounded bodies. |
| `90e75862da9eb36b1342fb0c8a62d5ef8f17f7ea` | App source compiled; test build failed | New Swift Testing expressions invoked a mutating struct method inside `#expect`; the method results now use local Booleans with all five assertions retained. |
| `93d6a019147fd4ad31f4de4332af694a525448ad` | Build failed before tests | New PDF password fixture option keys needed explicit `PDFDocumentWriteOption` qualification. |
| `6f3183f071c36cd660b963c56042ffd6782a99af` | Full Debug build-for-testing passed at 15:51:23 UTC, 464.95 seconds | Verified app/unit/UI products and unfiltered xctestrun in `master-wave6-6f3183f-20261130/compile-attempt-01/verified-prebuilt-products.json`. The 80-suite native run has real failures and is not an accepted regression pass. |
| `085becc148e6edf79acb01510fbaac888eac43c8` | Compile failed, exit 65; no tests ran | `job_b463a863f60e`; the coordinator exposes `readerToken`, not `session.readerToken`. Receipt directory: `master-wave7-085becc-20261130/compile-attempt-01`. |
| `429d9fac9dbc6fcbc4b92dab420d3ed3fad34823` | Compile failed, exit 65; no tests ran | `job_9edfedc388e7`; ReaderContainerView exceeded the SwiftUI type-check budget. The exact observer bodies were extracted without changing their order or guards. Receipt directory: `master-wave8-429d9fa-20261130/compile-attempt-01`. |
| `b930d4717cfa8f2fd9cb08660427c884bb24e99a` | Test target compile failed, exit 65; no tests ran | `job_f9e6ce9019c5`; the PDF permission fixture used the invalid `PDFAccessPermissions.allowsCopying` spelling. Receipt directory: `master-wave9-b930d47-20261130/compile-attempt-01`. |
| `a826634ee7060a659b1eea4b5710bceaf399438a` | Test target compile failed, exit 65; no tests ran | `job_fd23ef62b0c4`; the test accessed optional `snapshot.currentLocator.page` without unwrapping. Local source fix `98eae77` preserves the assertion. Receipt directory: `master-wave10-a826634-20261130/compile-attempt-01`. |
| `751379b9b5721a207de825644730c63910e5cde0` | Test target compile failed, exit 65; no tests ran | `job_baa09d74949a`, 17:55:53–17:57:20 UTC, 87.86 seconds. Two narration lease fixtures used a nonexistent partial Locator initializer. Local `8824318` uses `Locator.validated(..., charOffsetUTF16: 0)!`, preserving a nonnil exact zero. Receipt directory: `master-wave11-751379b-20261130/compile-attempt-01`. |

All native paths in this ledger are relative to
`/Users/m1/builds/vreader-readr-interface-20261127` unless stated otherwise.
Each failed compile directory retains `build-summary.json`, `failure.json` and
`build-for-testing.log`. The `751379b` source integration receipt is
`master-wave11-751379b-20261130/source-integration/verified-source.json`.
Compile-only fixture fixes are not native test passes.

The current native runtime findings include a newly written Foliate assertion
that mistakenly expected trimmed note text, although the retained native value
and existing contract preserve the padded draft verbatim; the test is corrected
without changing production. Two existing Bilingual race tests assumed a task
reached suspension after a yield and 20 ms. An actor-owned first-suspension
barrier now establishes that order while retaining all original assertions.
These corrections await the next native source gate. The unchanged `6f3183f` products were then isolated in fresh task-owned app
containers. Official results were: cached languages 3/3, bilingual behavior
23/23, and final-spread auto-turn 2/2 methods (3 parameter invocations) passed.
PDF thumbnails passed 8/9 methods (11 invocations overall); the immediate weak
PDFView deallocation assertion still failed. Foliate passed 3/4 methods, with
the padded-note expectation failure described above. The broad 80-suite run
was stopped by its 1,200-second watchdog at 16:14:13 UTC; its incomplete
xcresult has no official summary and is not included in any pass total.
The next build includes actual-suspension synchronization, bounded completion
polling, the corrected new note expectation, and separate bare/connected PDFKit
ownership diagnostic controls. The original lifetime assertion remains intact.

Source review verified the weak live PDF view/document connection,
stable mounted PDF surface, native thumbnail ownership, shared preference
keys, preserved metrics, shared annotation action routing and real Define
consumer. Native lifecycle, zoom, accessibility and large-document checks
remain required. The new regression cases cover late highlight mutation and
share completion arriving after a replacement highlight, session-scoped actions,
live provider revocation, Unicode source anchors, PDF exact-search destinations,
permission-gated extraction and native reading layout transitions.

### Complete reference and artifact evidence

The pinned Readr inventory covers **59 App Swift files** (35 import SwiftUI) and
**78 ReadrKit Swift files**. The ReadrKit scan found no UI framework imports or
concrete View/UIView/controller declarations. File counts are not screen counts.
The 59 App hashes/byte lengths and catalog rows passed an independent local
source review. ReadrKit evidence was collected independently on the native host;
its receipt SHA-256 is `0af22dac054d83d9fa6afefeeb798797230142d540697375db39833b5a6bd0ac`.

The native evidence owner verified **14 immutable encrypted archive objects,
888,452,711 bytes**. The first seven have cross-host restore proofs; the
remaining seven have encrypted remote readback, new-path restore on the same
Mac and native-format verification. These are different evidence boundaries.
The latest receipt is
`native-archive-receipts-20261130/closed-6f-and-reference/verified-receipts.json`.
Local originals remain retained: **zero unique source/evidence bytes were
retired**, so uploaded bytes are not reclaimed-space evidence. The complete
164,704,208-byte `242f12e` evidence tar retains SHA-256
`1e3fa4d6d13449341cda7a3850858ac1e01fd24a5990d8fba70b333cf6ab8c8b` and its
same-Mac restore plus actual xcresult inspection.

Five earlier Windows source bundles
(317a715, 6f802f8, 90e7586, 93d6a01, 6f3183f) total 339,475 verified bytes;
their immutable receipts retain individual source prerequisites and hashes.
The later Windows 085becc, 429d9fa, b930d47 and a826634 bundles also completed
encrypted put/get and Git-bundle verification. After an earlier HTTP 403,
`job_1e7a7f7aa11a` verified the last three at 17:47 UTC. These are same-host
restore proofs, with originals retained; they are separate from the 14 native
artifact objects and are not another cross-host restore or disk cleanup.
The 792-byte `751379b` source bundle completed the same put/get and Git-bundle
verification at 17:58:52 UTC, with SHA-256
`2a159e240f254c9e65edf4e30d18d2ec408d0a352674b19e42ede404de96124f`.
Its original is retained; this also proves same-host restoration only.

No physical iPhone or iPad was connected: all 41 enumerated device UUIDs matched
simulator inventory. Physical Hebrew audio, energy/thermal/long-duration playback
and physical accessibility acceptance remain unverified. Current reference
simulator products were initially absent. The exact pinned reference completed
an isolated build-for-testing at 16:36:10 UTC in 217.97 seconds, with all 15
package pins unchanged and a test-only capture driver. Candidate source,
compiled products and main package checkout hashes were verified unchanged.
The exact reference's capture job `job_c10fad59528a` then ran from 16:55:20 to
16:57:05 UTC (105.41 seconds): **1/1 passed, zero failures/skips**, retaining
four original PNGs and accessibility captures for Library, Original PDF,
Thumbnails and Contents. The receipts are
`master-reference-matched-acfa21a-20261130/reference-pdf-phone-02/capture-receipt.json`
and `visual-review.json`. Its build receipt is
`master-reference-matched-acfa21a-20261130/build-attempt-01/verified-reference-products.json`
(`job_e633d3d37587`). Both sides must use the 40-page PDF with SHA-256
`13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3`.
**Candidate visual parity remains pending.** Reference capture success does
not establish a VReader test or visual-comparison pass.
The original private device IPA remains retained but cannot substitute for that
simulator capture or for a new VReader release artifact.

### Integrated source awaiting the next native gate

The private candidate is prepared as **3.68.0 (1051)** in both project.yml and
the checked-in Xcode project; no build or IPA of that version is claimed yet.
PDF Reading View, live-copying-permitted bilingual/AI sources, exact search and
outline navigation, shared note drafts, and source ownership are integrated.
A page-beginning PDF narration fallback remains explicit, not paragraph precision.
Per-book appearance now keeps theme/typography out of global defaults for the
entire override session, restores CJK spacing, and preserves sibling bilingual/
metrics fields when custom appearance is enabled or disabled. Six unit methods
(seven expected parameter invocations) cover those boundaries; native results
are pending. A write failure preserves the prior scope and displays an error.

New strict native UI cases cover all five actual theme selections, font limits
and families, two-book/process-reopen isolation, PDF text/scanned/restricted
reading, source selection/note/reopen, real AI-provider forms and HTTP retry,
and actual OPDS transient download/save/cleanup. A real UTF-8 Hebrew fixture
adds right-first facing geometry, source progression, reversible page turns and
actual narrow/wide resizing. The installed public iOS XCUIAutomation header
supports `typeKey`; the case now sends public left/right-arrow key input and
must reproduce both exact RTL page texts. That source gate is pending native
execution and makes no physical-keyboard claim. The provider/catalog fixture
server binds only 127.0.0.1 with a task-owned random port, verifies the exact PDF
SHA, and records bounded request metadata without real keys. The owner retains
its exact PID, logs, receipts and native app-container inspection separately.
The canonical [native acceptance plan](NATIVE_ACCEPTANCE_PLAN_2026-11-30.json)
preserves every previous unit selector and all 19 baseline categories:

| Source-plan inventory | Exact count | Meaning |
| --- | ---: | --- |
| Main unit suites | 159 | Previous 142 plus 17 distinct additions; no old suite removed |
| Separate fixture suites | 2 | 161 unique unit/fixture suite selectors in total |
| Baseline UI executions | 33 | 16 unique methods reused across the specified families/formats |
| Additional UI executions | 29 | 25 unique methods, including five executions of the PDF lifecycle method |
| Combined UI executions | 62 | 41 unique UI methods; this is a bounded family/fixture plan, not a full Cartesian matrix |

The seven newly added source suites cover annotation mutation feedback, new
note session/presentation retries, readonly native PDF state, saved PDF
annotation navigation, the annotation-list handoff and native PDF link hit
testing. Their source inventory is 34 methods / 49 expected parameterized
invocations; it is not a full-unit or native pass count. The ten additional
preservation suites include the actual `BookmarkListViewModelLoadingTests`,
`BookmarkListViewModelMutationTests`, `BookmarkListViewModelToggleTests`,
`BookmarkListViewModelEdgeCaseTests`, `PersistenceBookmarkTests`,
`ReaderNotificationHandlerTests`, `HighlightCoordinatorTests`,
`ReadiumSelectionHighlightBuilderTests`, `ReadiumNoteNormalizeTests` and
`ReaderTapZoneRouterTests`. `PDFHighlightTapResolverTests` was already present
and is retained once. Filenames are not substituted for declared suite names.

Ten new UI methods are now explicit: three real web-selection cases
(Readium EPUB, Foliate AZW3, legacy EPUB), two native TXT/MD annotation lifecycle
cases, and five PDF cases for contents/bookmark CRUD, internal links, Hebrew
chrome with real rotation/resize, mixed text/image pages, and Reading View
single/facing/style/resize/reopen. The web cases require actual renderer IDs,
live AX text/frame-derived long presses, native Copy/Paste and stable persisted
UUIDs/excerpts/notes after process reopening. The five PDF methods are declared
on extensions of `ReadrPDFReadingInterfaceTests`, regardless of filename.
Every added gate remains **pending native**. The complete final union must run
against the final exact source and native products; historical passes cannot
satisfy it.

Oracle availability has separate observations. The earlier outage after the
16:08:47 UTC Heartbeat report ended with a verified successful root publication
at 17:27:43 UTC on `host_299cf75f6b338ecd` (hostname `torah-social`, Sentinel
label `tora-social-oracle`). The native owner reports a later success at 17:48
UTC; the selection owner's bounded-source completion has a verified successful
receipt at **17:49:18 UTC** (`at=1796060958`, return code 0). That completion
covers its web-selection source task, not this documentation or MASTER acceptance.

The authoritative host inventory checked by root at 18:02 UTC reports that the
Oracle host was **disabled by the user at 17:49:36 UTC** through the SentinelX
dashboard; enrollment remains intact. The 17:51 and 17:54 `agent_offline`
responses are retained as failed observations after that action. Monitoring is
suspended. No retry, re-enable, alternate SSH or reroute is attempted. The newly
connected `development-server` host (`host_d9371d7904a92eba`) is a different,
unverified host and is not a replacement route. Preserve the proven restoration
and pre-disable publications; do not extend the old outage over them or claim
fresh reports after disablement. Authorized local and existing Windows→Mac work
continues, with no Oracle bulk work or duplicate archive transfer.

## Implementation contracts retained through native acceptance

1. PDF Reading View needs an immutable extraction map with explicit empty or
   OCR-only pages and reversible source anchors; freeze this before pagination.
2. PDF search must retain page identity and exact UTF-16 range through navigation;
   it must not select an unrelated first occurrence elsewhere in the document.
3. PDF/Foliate selection adapters must feed the same menu while retaining native
   geometry/CFI and token cancellation.
4. Appearance follows the reference compact component structure, with retained
   VReader controls clearly accessible in the same native surface. Five themes
   and 44 pt targets may require two rows on compact widths.
5. Listening needs explicit source context. A selection-relative offset must not
   be treated as a document-global follow position. System and HTTP capabilities
   are tested separately; unavailable controls must not promise an effect.

All rows remain in progress until their native evidence and independent audit
are complete. Source implementation alone is not a pass.

### Facing-page plan — independent review conditions

The PDF/source-mapping owner approved the plan conditionally on 30 November:
persist a `prefersFacingPages` Boolean beside the unchanged scroll/paged raw
values, and use each existing engine's capability. Readium receives its public
column-count preference only from the live navigator's measured width.
TextKit uses its existing paginator and one native text view per visible page.

- Preserve an independent UTF-16 source anchor, including when it lies in the
  second column. Normalizing a displayed spread must never replace that anchor.
- Both columns use one range adapter composed as page-local → chapter/rendered
  text → original source. MD and bilingual mappings remain authoritative.
- A readonly page-range accessor reads the second page without navigating the
  shared navigator. Pagination and rendering use identical gutter, per-column
  insets, text styles, safe areas and chrome deductions.
- Test odd final spreads, chapter boundaries, logical forward/backward,
  RTL visual order, rotation/resize, Unicode and rapid layout changes.
- Native UITextView selections are within one column; a drag cannot cross two
  independent views. Do not claim cross-gutter selection. Preserve the active
  source selection/draft or dismiss only its matching token during relayout.
- The two-page option is enabled only for a proven active-engine capability;
  a narrow window uses one page without erasing the preference.

Appearance independent source audit accepted the retained bindings and native
presentation. Its requested explicit heading traits were applied to the
captioned section wrapper; native accessibility/size checks remain pending.
