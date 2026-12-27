# Changes

## 2026-12-27

### Asufot PDF text preservation after capture replay

- **Before** — A widened word in an otherwise normally spaced line could lose a search hit and split a saved range. TOC leaders and folios voted for a gutter, short unequal columns lost theirs, and repairing interleaved rows rewrote unrelated paragraph and blank-line separators. Hebrew and Roman folios could still detach. A wide label indent could win over the real gutter, cutting a drag short. Copying an empty gap could join two rows into a false search hit. Testing the gap between individual glyphs split wide or touching raised references from their words and shifted saved anchors. A raised prefix could also move into the preceding line.
- **Now** — Require distinct ordinary and shifted advances within the affected run, protect Hebrew joining signs, marks and final forms, and require independent evidence for an isolated gap. Check the whole numeral margin and rank independent text flows before comparing column widths. Reorder overlapping rows locally and retain existing separators at intact boundaries and between neighbours that move together. Insert a break at a native join only when both sides have comparable letter runs on clearly separate baselines, including during fallback. Keep raised runs with their native text and protect the preceding line from reordering through an overlapping reference. Rows made adjacent by reordering still receive a separator.
- **Why** — Line-wide averages conceal local tracking. Multiple PDF runs can belong to one margin, and a wide indent can move a true gutter outside the middle half of the page. A changed paragraph break can create a false search hit. A raised marker can have a separate baseline inside one word. A single pair of boxes cannot establish two body lines.
- **Do not break** — Preserve correct native bytes, continuous in-column drags, section boundaries, hit counts and saved offsets. The regression fixture records 884 earlier synthetic layouts against bc04f293, including the later corrections and native footnote and folio separators. Keep both masked Mac replays and their authored expectations intact. Keep exact reference quotes, saved rectangles and subsequent UTF-16 offsets. When a raised rectangle encloses other glyph centres, exact restoration can still fail. Keep the original anchor in that case.

### Asufot Hebrew PDFKit capture replay

- **Before** — Interleaved rows forced a fallback to native order. Overlapping selections inside joined words scrambled letters. The spacing tests assumed exposed gaps even when PDFKit divided the advance between touching boxes. An unmeasured pointed letter counted as stretched and could suppress all spaces on its line, shifting later offsets.
- **Now** — Live capture and replay share UTF-16 iteration and selection checks. Reassemble verified reversed rows from their individual glyphs and split overlapping reversed runs at the shared edge before ordering them. Compare touching pairs with other justified lines and require a measured or independently repeated adjustment. Exclude unmeasured advances from both sides of tracking votes. Resolve competing pairs using measured ordinary neighbours. Added both masked Mac dumps to the test bundle and checked authored lines, native offsets, snippets, drag restoration and both match rectangles.
- **Why** — All unmatched selections in these dumps are newlines. Their character bounds can point elsewhere. Native row ranges overlap and even a compressed line can have missing spaces with no exposed gap. An unfamiliar grapheme gives no evidence of tracking.
- **Do not break** — Preserve native spaces, uniform tracking, ambiguous layouts, unrelated damaged lines, exact anchor checks and cancellable capture slices. Keep character bounds diagnostic only. A missing space directly beside niqqud remains unfilled, without moving the break inside a neighbouring word.

### Asufot Hebrew PDF reading order, selection and search

- **Before** — Independently placed Hebrew words could arrive reversed, joined or broken across columns. Drags omitted words and navigation trusted matching text without proving position. Earlier repairs also split tracked headings, mistook aligned spaces for gutters and changed unaffected lines. Missing glyphs split physical columns, identical words could silently trade anchors, and indexed phrases could cross a native newline between columns.
- **Now** — The model defaults to the original text and whitespace. Physical lines and columns are identified once. Repairs use opposing Hebrew run positions, false breaks on the same baseline or corroborated word spacing. Damaged lines retain their text and column. UTF-16 mappings track movement independently of text equality. Complete native coverage is required for saved quotes, notes and highlights. An incomplete conversion leaves the saved anchor intact. The literal quote restores whitespace at the edges of a selection.
- **Now** — Live and indexed matching, token offsets and snippets respect separate section starts, even on byte-identical pages. PDF indexes missing this metadata refresh. PDFKit capture runs in cancellable slices, ordering and searches run on a worker and the caches have byte limits. A prepared page source retains geometry through projection. A handle change needs a shared stationary edge. Added the words and visual fixtures, a review layout table, generated pages, index migration and interaction tests, and corrected the iOS test fixture reference.
- **Why** — PDFKit text, character bounds, find ranges and physical selections can disagree. Text equality cannot prove a location. Alignment, tracking or one unusual advance alone cannot prove word or column breaks.
- **Do not break** — Keep good pages byte-identical, page numbers stable, native multi-page actions, permissions, saved anchors, uncapped search and independent paint. The reader handoff must ship together for projection, mode and page transitions, selection dismissal, replacement menus and drag actions. Those interface edits, Apple compilation and iPad paint and latency checks remain pending.

### Asufot PDF final review

- **Before** — Marginal labels and TOC numbers could form columns, unpositioned words moved between rows, punctuation hid reversed glued runs, and aligned tracking split words. A drag could save a range that restoration and Listen rejected. Concurrent index opens raced during migration and restarting activation could lose the pending resume.
- **Now** — Keep separated labels and leaders with their entries, keep unpositioned text with its native row, compare Hebrew letters across punctuation and require independent spacing evidence. Drag, restoration and Listen share whole-run verification. Schema creation is serialized across connections in the app. The pending reader handoff retains resume intent through cold page changes. Added regression layouts, a single-page JSON replay loader, and concurrent-open and round-trip tests.
- **Why** — A margin or repeated gap alone cannot prove text order. A missing individual box can still belong to a complete verifiable native run. Each SQLite connection has its own lock.
- **Do not break** — Preserve native list and TOC bytes, real columns with inline numbers, exact quote and rectangle checks, strict rejection of incomplete legacy anchors and existing index contents. Apply the reader handoff with the model changes.

### Asufot PDF columns and list labels

- **Before** — Repeated labels, verse numbers and index references could detach from the lines they described. Short parallel passages could lose a column, interrupting searches and drags. The separate commentary pass mistook top-aligned 8-point labels beside 12-point quotations for a column and could move a folio or mix notes with text around a heading. The word-length filter discarded real gutter votes when narrow notes began midway down a page. Requiring letters immediately beside the gutter also merged two-column indexes and lists when only a detached number or bullet faced the gap. This mixed entries and prevented saved highlights from reopening. Masked replay could accept a mismatched selection when different letters had the same mask.
- **Now** — Use ordinary section handling for all pages. Each baseline contributes at most one gap. Measure the usable gap inside the central half, keeping the exception for comparable facing blocks. Check for letters anywhere on each side of the gap. Count both letters and digits when measuring the continuous run facing it. Short phrases can vote without a word-length test. Three weak rows suffice when PDFKit emits one column then the other. Interleaved weak rows still need five. With digits or numeral punctuation, a majority of numeral rows identifies a reference margin even if numbers repeat or restart. With bare alphabetic words, require an entirely numeral-shaped trailing margin so mixed verse retains its gutter. Replay respects the original selection match flag.
- **Why** — Top-aligned lines of different sizes have different bottom edges. That difference cannot establish a commentary column. A short phrase such as כי אם still provides evidence of a gap. An entry can have only one word, with its number or bullet printed separately. The tests cover exact text, search, selection and saved rectangles for one-word and multiword entries in both native and interleaved order.
- **Do not break** — Preserve correct native text byte for byte, keep labels and citations with their paragraphs, retain folio positions and protect searches, drags and saved ranges across numbered paragraphs and spanning lines. Short weak passages and unmarked leading references can remain ambiguous. **Known limits** — At a 53-point indent, the five פירוש captions form a separate block, with a section break at offset 40. Searching from פירוש 1 into its paragraph yields no hit, as on `e448a424`. Side commentary with independent spacing or notes on both sides can interleave with the body, interrupt a search or shorten a drag. The affected layouts retain every word and check the search and selection results recorded on `e448a424`.

### Asufot PDF brackets in Hebrew text

- **Before** — iOS PDFKit could return printed parentheses such as ")פרק מו(". Earlier repairs could reverse markers, comparisons, Latin expressions and open intervals or move a saved quote. Reordering another row split a citation at its spaces. Numbered citations stayed reversed, and uncertain pairs or a wrapped citation could suppress clear pairs.
- **Now** — Check flat outward pairs independently on each physical line and column. Track unmatched openings in order so a list marker cannot cancel a later opening. Preserve square pairs containing a comma or semicolon. Round citations may include one separate number of up to four digits after at least two Hebrew letters. Only a confirmed Hebrew pair can support an enclosed multiword name or consecutive labels. Leave a two-line printed citation untouched and resume on later lines when its shape is clear and no later unmatched close suggests a conventional group. Ambiguous wraps can still suppress repairs. Native copy uses the page’s bracket shapes only for a continuous, fully mapped selection with unchanged UTF-16 length and otherwise identical text.
- **Why** — A space can lack a glyph. Keep native UTF-16 ranges for shape-only changes. On reordered pages, saved quotes and native copy retain selected edge whitespace only when the gap is identical between the same neighbours in the same row and column. Resolve quote and context together across bracket spellings and decline conflicting locations. Retain unreleased search index version 5 to refresh version 4 text and digests.
- **Do not break** — Preserve correct bytes, open intervals, isolated markers, inequalities, functions, phone numbers and nested groups. Keep both citation spellings anchored through unrelated row changes, with no added glyphs. Check copy and search against both capture replays. Use `sameLiteral` only with independent position checks. Keep `aSavedQuoteWithMixedBracketsNeverMovesToAnotherPlace` and `ReadrPDFGeometryIntegrationTests` intact.
- **Known limits** — Copy still declines separate ranges that omit a space, reversed native words can prevent logical-only quote lookup without independent position evidence, punctuation after a wrapped citation can suppress later repairs, and square citations containing a comma or semicolon remain reversed.

## 2026-12-26

### Hanlin read delivery

- **Before** — Hanlin `71a49a32` needed a hand-pasted patch for the final read delivery check.
- **Now** — The locked SDK includes `HanlinApplicationReadDeliveryAuthority`.
- **Why** — A fresh checkout can build without editing SDK sources.
- **Do not break** — Keep `NavonReaderTools` conforming to the protocol and recheck access before delivering a read.

### GitHub build inputs

- **Before** — iTorahDiagnosticsKit came from `ssh://development-server`.
- **Now** — The project and lock use GitHub HTTPS at the same revision. The README explains setup and a test checks package sources and the Hanlin pin.
- **Why** — A fresh clone should build with GitHub access alone.
- **Do not break** — Keep package locations and pins in sync. The Hanlin pin needs the read delivery check, the main-queue save observer and the published document check. The installer needs Python 3.11. Fail the check if GitHub cannot verify the SDK.

### Asufot opening screen

- **Before** — The working branch had no Asufot opening.
- **Now** — The merged opening shows pages forming a book against the launch colour.
- **Why** — Give Asufot its own opening on a full launch.
- **Do not break** — Preserve direct document and link opening, second windows, Reduce Motion, permission texts, release signing and the libssh2 archive fix.
