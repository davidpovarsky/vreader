# Readr living master — execution and evidence ledger

The requested source is Readr `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`.
The recovered starting candidate was `70f476f72257b79f617597d1b8ec46669c109248`.
The latest completed native build recorded here is private Windows source
`6f3183f071c36cd660b963c56042ffd6782a99af`; subsequent integration work is still
under review. The final accepted source and IPA are not established yet.
The Asana master is `1221011945572467` in project `1219716832130149`.
This is an execution ledger, not an acceptance declaration. The living master
stays open; a child closes only after its own evidence is attached.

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

## Recovered evidence and current status — 30 November, 16:49 UTC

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

The native evidence owner verified twelve immutable encrypted archive objects,
**749,283,566 bytes**, with retained local originals. The first seven have
cross-host restore proofs. The eighth, the complete 164,704,208-byte `242f12e`
test-evidence tar, has a new-path restore on the same Mac plus actual xcresult
inspection; it is not represented as another cross-host restore. Its SHA-256 is
`1e3fa4d6d13449341cda7a3850858ac1e01fd24a5990d8fba70b333cf6ab8c8b`.
Four additional historical IPA/symbol objects (158,231,723 bytes) completed
remote readback, new-path restore and ZIP CRC verification at 16:07:30 UTC.
Originals remain retained. No unique source/evidence bytes were retired.
Five recent Windows source bundles
(317a715, 6f802f8, 90e7586, 93d6a01, 6f3183f) total 339,475 verified bytes;
their immutable receipts retain individual source prerequisites and hashes.

No physical iPhone or iPad was connected: all 41 enumerated device UUIDs matched
simulator inventory. Physical Hebrew audio, energy/thermal/long-duration playback
and physical accessibility acceptance remain unverified. Current reference
simulator products were initially absent. The exact pinned reference completed
an isolated build-for-testing at 16:36:10 UTC in 217.97 seconds, with all 15
package pins unchanged and a test-only capture driver. Candidate source,
compiled products and main package checkout hashes were verified unchanged.
Same-fixture visual capture and review still remain required.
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
actual narrow/wide resizing; hardware keyboard coverage is not inferred. The provider/catalog fixture
server binds only 127.0.0.1 with a task-owned random port, verifies the exact PDF
SHA, and records bounded request metadata without real keys. The owner retains
its exact PID, logs, receipts and native app-container inspection separately.
The current plan contains 142 unit suites, the 19 baseline categories and
19 additional UI invocations. The existing full regression categories and every new selector must run on
the final candidate; source assertions and inventories are not runtime passes.

Oracle Sentinel and the configured Windows→Oracle SSH route are unavailable.
The last confirmed Heartbeat publication is 16:08:47 UTC; no fresh publication
is claimed. Native work continues through the verified existing Windows→Mac
route, with occasional relay timeouts recorded separately from build results.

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
