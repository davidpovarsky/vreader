# Readr living master — execution and evidence ledger

The requested source is Readr `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`.
The recovered VReader candidate is `70f476f72257b79f617597d1b8ec46669c109248`.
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

## Recovered evidence and current status

`70f476f` built successfully but the focused UI suite passed only two of three
cases: EPUB Contents→Search and TXT contents/search retained content; the More
route reached Book Details but bilingual setup exposed three elements with
one root ID. Full regression/release did not run after that failure. Older
512-pass results and the `f11434d` IPA are historical, not current acceptance.

The first `242f12e` build attempt stopped during SDK module emission because
the Mac filesystem filled. No tests ran in that attempt. Only reproducible,
task-owned comparison caches were retired after verifying retained IPA hashes.
Current build/test outcomes are pending native receipts.

Wave 1 source review verified the weak live PDF view/document connection,
stable mounted PDF surface, native thumbnail ownership, shared preference
keys, preserved metrics, shared annotation action routing and real Define
consumer. Native lifecycle, zoom, accessibility and large-document checks
remain required. The new regression cases cover late highlight mutation and
share completion arriving after a replacement highlight.

## Open implementation contracts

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
