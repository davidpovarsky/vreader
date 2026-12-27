# Changes

## 2026-12-27

### Keep the external connection dependency in sync

- **Before** — The project and SwiftPM used iTorahAccountKit at `f25c8406`.
- **Now** — XcodeGen, the Xcode project and Package.resolved pin `93b94d5e`.
- **Why** — Use the same connection catalog revision as the other host apps.
- **Do not break** — Keep all three pins aligned and leave the Hanlin SDK and reader views unchanged.

### Run the same Asufot actions from external agents and Shortcuts

- **Before** — The reader only contributed actions to Navon. Its offline library and open chats did not constitute an authenticated host.
- **Now** — The foreground host exposes the original Navon contribution through HanlinHostDispatcher to an authenticated App Intent and the AccountKit-backed gateway. The library can work without a displayed chat. Reader and attachment actions still require a matching live source.
- **Why** — Keep one set of action IDs, schemas, permissions, history guards and native effects. The gateway validates the enrolled account, device, namespace and agent grant.
- **Do not break** — Preserve the verified Hanlin iPad checkout and its UI fixes. After installing the locked SDK, run `python3 scripts/prepare_external_bridge.py` to stage only the exact shared bridge core over a separate copy. Keep background, lock, account change and stale-source invalidation. See `AsufotAgentActionTests` and `scripts/__tests__/external-agents.test.py`.

### The chat and the book disagreed about the tab bar

- **Before** — An open book hides the tabs, while the chat beside it asked for them to be shown. On an iPad the bar could then come and go behind the scenes, and each change laid out the whole app again.
- **Now** — The pinned Hanlin revision sets no tab bar inside a host app.
- **Why** — Only the page that hides the tabs should decide. `AssistantTabBarGate` stays, for SwiftUI's own updates.
- **Do not break** — Nothing shown in the assistant's panel may set the tab bar.

### Saving a book or conversation no longer starts assistant work

- **Before** — Every save anywhere in the app made Hanlin reschedule its agents and publish its settings, and opening a chat rewrote catalog rows that had not changed.
- **Now** — The pinned Hanlin revision reacts only to saves of its models, keys and prompts, and writes only fields that differ.
- **Why** — The reader saves its position often, so unrelated saves kept the main thread busy.
- **Do not break** — Keep the full catalog repair before each chat. Hanlin's own CHANGES has the details.

### OPDS catalogs that link back to a loaded page

- **Before** — Load More remained available when a catalog linked to itself or an earlier page.
- **Now** — Each feed remembers successful request and response URLs. A repeated next link ends paging and leaves the combined entries in place.
- **Why** — Deduplicating entries alone allowed the same pages to be fetched indefinitely.
- **Do not break** — Failed requests remain retryable. A successful refresh starts fresh, and each entry keeps its original base URL.

### Consecutive centred pages in fixed-layout Kindle books

- **Before** — Opening a spread with two consecutive centred pages lost the first page.
- **Now** — Foliate starts a new spread for a centred page whenever the current spread already contains a page.
- **Why** — The layout checked the left and right slots but could overwrite the centre slot.
- **Do not break** — Keep covers, incomplete pairs, explicit sides and single-page mode working in both reading directions.

### The open chat was built again each time the book was drawn

- **Before** — While the chat was open over a book, every drawing of the book's page handed the window a new copy of the chat. The window then drew itself again, with the book in it.
- **Now** — The chat is handed over when it opens, and again only when a plain value it was built from changes: the book's session, a passage to ask about, or what the PDF allows.
- **Why** — One small change anywhere redrew the whole app, sometimes many times over, and a slow or busy device stopped responding.
- **Do not break** — A new plain value used in `aiSheet` has to be added to `aiSheetInputs`; bindings and state read later do not. Regression: `AssistantPresentationTests`.

### The chat's message field kept the app busy

- **Before** — With the chat open, every drawing pass of its message field read the list of tools, skills and agents again. On a slow or busy device the whole app stopped responding.
- **Now** — The pinned Hanlin revision keeps that list until something in it changes.
- **Why** — The list almost never changes while a chat is open.
- **Do not break** — Do not pin a Hanlin revision without `HanlinComposerCapabilities.mountedCatalog`.

### The bar's edge after changing the reading theme

- **Before** — After a theme change in a scrolling EPUB, a strip in the old theme's colour could stay behind the top buttons until the page was scrolled.
- **Now** — The edge is taken away for a drawn frame and put back, and this is repeated twice shortly after the change, unless the theme changed again. The web page is also given the new colour for the area under it. Both EPUB readers do this: the paged one and the scrolling one.
- **Why** — Hidden and shown in the same pass, the edge kept its old colour. On a busy device WebKit also answers the script before it has drawn the new colour, so a single redraw came too early.
- **Do not break** — Keep the wait between hiding and showing, and the repeats.

### The AI Chat row in the sidebar

- **Before** — "AI Chat" stood in the middle at the foot of the sidebar, touching the line above "AI Assistant Settings".
- **Now** — It starts at the same edge as the row below it, and the whole row can be tapped.
- **Why** — It looked out of place beside the other rows.
- **Do not break** — Keep both rows on one edge, in English and in Hebrew.

### Opening the chat again after closing it

- **Before** — After the assistant was closed once, opening it again showed "The previous chat is still closing" until the app was restarted. Moving to another book did not help, and the last draft was not saved.
- **Now** — `NavonOwner` gives Hanlin two checks. An open chat needs its surface on screen. The last save while closing needs only the same account and library.
  The Hanlin pin also holds the second half: the chat view no longer shuts its own writer down when it disappears before the chat is retired. It holds the model search fix as well: a new search starts at the top of the list.
- **Why** — One check served both, and it included "is the panel open", which is always false by the time the chat closes. Hanlin made the same mistake once more on its own side.
- **Do not break** — Do not pass the surface's `validate` as `validateFinalWriteAuthority`. Regression: `closingTheSurfaceDoesNotRefuseItsLastSave`, and `ReaderAIEntryInterfaceTests` now fails on the error screen.

### Ask and Translate from a PDF selection

- **Before** — "Ask" or "Translate" on selected PDF text opened an empty chat. A PDF or Readium selection has no text offsets, and the request was dropped as invalid.
- **Now** — A selection with no offsets at all is accepted, and its text goes into the empty composer. A selection with only some offsets, or wrong ones, is still refused.
- **Why** — The reader asked about a passage and the assistant did not get it.
- **Do not break** — Nothing is sent by itself; the text is only a draft. Regression: `selectionWithoutOffsetsIsAskedAbout`.

### Brackets in copied PDF text

- **Before** — Search found "(פרק מו)", but selecting the same words in a Hebrew PDF still copied, asked about and saved ")פרק מו(", because an ordinary selection used PDFKit's own text.
- **Now** — `ReadrPDFSelectionSnapshot` takes the bracket shapes from the prepared page model. The rest of the text stays PDFKit's.
- **Why** — The menu, the assistant and saved highlights must use the text that search uses.
- **Do not break** — Keep PDFKit's text when the page model is not ready or cannot map the ranges exactly, and never prepare a page here: this runs on every change of a selection. Regression: `ReadrPDFSelectionSnapshotTests`.

### Hanlin pin with the opening work

- **Before** — The pin was a revision without two of Hanlin's opening changes, because they made the SDK installer reject the published MiniApp package.
- **Now** — The pin holds all of the opening work, with the two packaged files back at their published content.
- **Why** — One Hanlin revision must both install from GitHub and hold every fix.
- **Do not break** — Do not get past the installer's fingerprint check. Change the packaged files only together with a new published package.

### Hanlin's engine stopped the app on a device

- **Before** — Hanlin starts an embedded Node engine soon after the assistant opens. It reserves a 4 GiB block of address space. Hanlin's own apps ask for the Extended Virtual Addressing entitlement; Asufot did not, so an iPad could refuse the block and the engine stopped the app. The simulator does not have that limit.
- **Now** — The app asks for the entitlement in Debug and Release. The Hanlin pin includes a check that reports an error instead of stopping the app when there is no room.
- **Why** — A host app does not inherit the entitlements of the SDK it embeds.
- **Do not break** — Do not drop the entitlement to get past a signing error. Turn on the capability for the App ID and renew the "VReader iTorah App Store" profile. Keep the Hanlin pin at a revision with the check. Regression: `scripts/__tests__/hanlin-address-space.test.sh`; pass it the signed app before an upload.

### One background for the AI panel

- **Before** — In a reader the panel's top row was the system's grey, the chat below it was white, and the pages without a background of their own showed the book theme's paper.
- **Now** — The row, the chat and its pages all stand on the system background, in both the side panel and the sheet, from a book and from the library.
- **Why** — The row looked like part of another screen.
- **Do not break** — Hanlin's chat draws in system colours. Do not put the reader theme's paper or ink behind it without changing the chat too, or text can become unreadable in a dark theme.

### AI assistant settings read the wrong store

- **Before** — Hanlin's settings, which have their own `NavigationStack`, opened inside a second one. SwiftUI merged the two, so every page pushed from there used Asufot's store. The provider list and the prompt library were empty, and saving the user details reported success without saving.
- **Now** — All six entry points present `NavonSettingsDestination` as the root of a sheet. The row in Settings opens a sheet, like the other entry points, instead of pushing.
- **Why** — Pushed pages take their environment from the outermost stack.
- **Do not break** — Never wrap or push `NavonSettingsDestination` in a `NavigationStack`. Guarded by `testSettingsRetainsStorageReadingAndAIEntries`.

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
- **Do not break** — Keep good pages byte-identical, page numbers stable, native multi-page actions, permissions, saved anchors, uncapped search and independent paint. The reader handoff must ship together for projection, mode and page transitions, selection dismissal, replacement menus and drag actions. Apple compilation and iPad paint and latency checks remain pending.

### Asufot PDF final review

- **Before** — Marginal labels and TOC numbers could form columns, unpositioned words moved between rows, punctuation hid reversed glued runs, and aligned tracking split words. A drag could save a range that restoration and Listen rejected. Concurrent index opens raced during migration and restarting activation could lose the pending resume.
- **Now** — Keep separated labels and leaders with their entries, keep unpositioned text with its native row, compare Hebrew letters across punctuation and require independent spacing evidence. Drag, restoration and Listen share whole-run verification. Schema creation is serialized across connections in the app. The pending reader handoff retains resume intent through cold page changes. Added regression layouts, a single-page JSON replay loader, and concurrent-open and round-trip tests.
- **Why** — A margin or repeated gap alone cannot prove text order. A missing individual box can still belong to a complete verifiable native run. Each SQLite connection has its own lock.
- **Do not break** — Preserve native list and TOC bytes, real columns with inline numbers, exact quote and rectangle checks, strict rejection of incomplete legacy anchors and existing index contents. Apply the reader handoff with the model changes.

### Asufot PDF columns and list labels

- **Before** — Repeated labels, verse numbers and index references could detach from the lines they described. Short parallel passages could lose a column, interrupting searches and drags. The separate commentary pass mistook top-aligned 8-point labels beside 12-point quotations for a column and could move a folio or mix notes with text around a heading. The word-length filter discarded real gutter votes when narrow notes began midway down a page. Requiring letters immediately beside the gutter also merged two-column indexes and lists when only a detached number or bullet faced the gap. This mixed entries and prevented saved highlights from reopening. Letting all comparable text blocks bypass the central half detached dates from holidays in short tables between paragraphs. In three-cell calendars a competing gap could still split a holiday from its date even when the balanced gap was too narrow after clipping. Rows with a single eligible gap could also trigger an override on other rows, separating short index entries from their two references. Requiring five interleaved compact rows also merged genuine three- and four-row columns. Masked replay could accept a mismatched selection when different letters had the same mask.
- **Now** — Use ordinary section handling for all pages. Each baseline contributes at most one gap. Choose the most balanced ordinary gap before measuring its usable width inside the central half. Comparable text blocks sharing a gap across at least three rows can override a weaker label indent only if the balanced gap retains at least 1.2 glyph heights inside that central half. Only rows with competing ordinary gaps count toward the override. Include those where caption width made the shared gap the balanced choice. Check for letters anywhere on each side of the gap. Count both letters and digits when measuring the continuous run facing it. Short phrases can vote without a word-length test. Three compact rows suffice when both sides vary. Repeated weak captions still need five rows. Native column order can confirm three rows of isolated words. With digits or numeral punctuation, a majority of numeral rows identifies a reference margin even if numbers repeat or restart. With bare alphabetic words, require an entirely numeral-shaped trailing margin so mixed verse retains its gutter. Replay respects the original selection match flag.
- **Why** — Top-aligned lines of different sizes have different bottom edges. That difference cannot establish a commentary column. A short phrase such as כי אם still provides evidence of a gap. An entry can have only one word, with its number or bullet printed separately. A short table can have equally wide cells at the edge of a full-width paragraph. A competing gap must not give a discarded row a vote. Tests keep the weekday, date and holiday together through search, drag and restoration of the saved 23-character highlight at offset 56. The same checks protect short index entries and both references. Tests also cover short interleaved columns, detached captions and one-word and multiword entries in both native and interleaved order.
- **Do not break** — Preserve correct native text byte for byte, keep labels and citations with their paragraphs, retain folio positions and protect searches, drags and saved ranges across numbered paragraphs and spanning lines. Short weak passages and unmarked leading references can remain ambiguous. **Known limits** — At a 53-point indent, the five פירוש captions form a separate block, with a section break at offset 40. Searching from פירוש 1 into its paragraph yields no hit, as on `e448a424`. Side commentary with independent spacing or notes on both sides can interleave with the body, interrupt a search or shorten a drag. The affected layouts retain every word and check the search and selection results recorded on `e448a424`.

### Asufot PDF brackets in Hebrew text

- **Before** — iOS PDFKit could return printed parentheses such as ")פרק מו(". Earlier repairs could reverse markers, comparisons, Latin expressions and open intervals or move a saved quote. Reordering another row split a citation at its spaces. Numbered citations stayed reversed, and uncertain pairs or a wrapped citation could suppress clear pairs.
- **Now** — Check flat outward pairs independently on each physical line and column. Track unmatched openings in order so a list marker cannot cancel a later opening. Preserve square pairs containing a comma or semicolon. Round citations may include one separate number of up to four digits after at least two Hebrew letters. Only a confirmed Hebrew pair can support an enclosed multiword name or consecutive labels. Leave a two-line printed citation untouched and resume on later lines when its shape is clear and no later unmatched close suggests a conventional group. Ambiguous wraps can still suppress repairs. Native copy uses the page’s bracket shapes only for a continuous, fully mapped selection with unchanged UTF-16 length and otherwise identical text.
- **Why** — A space can lack a glyph. Keep native UTF-16 ranges for shape-only changes. On reordered pages, saved quotes and native copy retain selected edge whitespace only when the gap is identical between the same neighbours in the same row and column. Resolve quote and context together across bracket spellings and decline conflicting locations. Retain unreleased search index version 5 to refresh version 4 text and digests.
- **Do not break** — Preserve correct bytes, open intervals, isolated markers, inequalities, functions, phone numbers and nested groups. Keep both citation spellings anchored through unrelated row changes, with no added glyphs. Check copy and search against both capture replays. Use `sameLiteral` only with independent position checks. Keep `aSavedQuoteWithMixedBracketsNeverMovesToAnotherPlace` and `ReadrPDFGeometryIntegrationTests` intact.
- **Known limits** — Copy still declines separate ranges that omit a space, reversed native words can prevent logical-only quote lookup without independent position evidence, punctuation after a wrapped citation can suppress later repairs, and square citations containing a comma or semicolon remain reversed.

### Asufot PDF view edits and the selection menu

- **Before** — The corrected PDF text existed only in the model: the reader still selected, copied and painted PDFKit's own order. In the first draft of the view edits the corrected text was kept only if `PDFView.currentSelection` returned the same object after the settle delay. PDFKit may return a new object, or move the range inside the same one, so the menu could use the original word order, or corrected text of an older range, without any sign.
- **Now** — The reader views prepare the page model before activation, turns, jumps and actions, and a drag in reversed or two-column text selects the corrected range. `ReadrPDFSelectionObserver` remembers the page and character ranges and compares them by value (`ReadrPDFInteractionState.keepsMapping`). Falling back is logged without any text.
- **Why** — Copy, Ask, Listen and highlights must all use the text that is painted as selected.
- **Do not break** — Do not compare `PDFSelection` objects by identity. Regression: `ReadrPDFInteractionStateTests`.

### Hanlin user details message

- **Before** — Saving the user details in the assistant's settings worked, but showed "Save Failed".
- **Now** — The Hanlin pin includes the revision that shows the right message.
- **Why** — The reader was told that saved details were lost.
- **Do not break** — Do not move the pin to a Hanlin revision without this fix.

### Asufot PDF selection drawing and handles

- **Before** — The corrected text was right in the menu, but the page showed another area and the handles sat in other lines. UIKit draws everything between the first and last native character, and a PDF that stores its words out of order has other lines between them.
- **Now** — `ReadrPDFSelectionPainter` gives the system's highlight and handles the corrected lines, also while the finger is down. Dragging a handle moves that end of the corrected text and keeps the other end in place.
- **Why** — The screen must show the same text that Copy and Ask will use.
- **Do not break** — Keep the system highlight and handle views, and pass their own values through when nothing was corrected. UIKit does not add replacement views to a selection already on screen, so the painter adds them. The handle gesture must not run together with PDFKit's gestures. Regression: `ReadrPDFSelectionPaintTests`; the drawing itself needs a real drag and a screenshot in the simulator.

### Asufot PDF selection after the finger lifts

- **Before** — PDFKit keeps moving the selected range after the finger lifts, and sometimes reports the first change only then. The bridge ignored a drag with no change during the touch, and cancelled its correction when a later change arrived. The reader then showed PDFKit's own range, which could start lines above the finger.
- **Now** — A lifted drag keeps its two finger points for five seconds. Any other range PDFKit reports in that time, also after the corrected one was shown, starts the correction again after a short pause, three times at most. A new touch, a cleared selection or reading view ends it. A quick swipe that changed no selection is not kept. While a newer range is prepared the shown one keeps its corrected text, in case PDFKit returns to it. Ranges are compared by the visible characters they cover, however PDFKit splits them. The correction is attached only when PDFKit accepted the same characters, and only to a page still on screen. Clearing the selection ends the drag at once.
- **Why** — The unit tests called the model directly, so they passed while a real drag in the app stayed wrong.
- **Do not break** — Do not require a selection change before `.ended`, and do not forward a range that `NativeDrag.change` marks for correction. Regressions: `aRangeReportedAfterTheFingerLiftsIsStillCorrected`, `clearingTheSelectionEndsTheLiftedDrag`, `returningToThePublishedRangeRestoresItAndKeepsTheDragOpen` and `theSameCharactersAreOneSelectionHoweverTheyAreSplit`. Check a real drag in the simulator too.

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

## 2026-12-27 • Signed device enrollment

The account bridge previously supplied an installation label without proof of possession. Use AccountKit 920a9883c9b71efe6d5afc109edfbb921946eb99 to sign the issuer's challenge for the exact live namespace and scene. The same device digest must reach gateway registration. Preserve the app's own active-account checks, consent, dispatcher and unrelated transports. No screen or entitlement changes.

## 2026-12-27 • Share the installed Hanlin modules with the Asufot bridge

The full second SDK staged by 32eacff5 gave Clang six NativeScript module redefinitions. Stage only the four changed Swift files at c1e953e. The package manifest, native targets, unchanged Swift and Objective-C sources and artifacts all refer to the original ddb6f289 checkout. Rerun python3 scripts/prepare_external_bridge.py before Xcode resolution. Never edit files through the generated links. Keep the host revision and each package product and module unique. Run `python3 -B scripts/__tests__/external-agents.test.py` with the locked Hanlin Git objects in a sibling clone. An unsigned simulator build remains pending.
