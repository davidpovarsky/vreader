# VReader interface preservation matrix

## Scope and baseline

This redesign applies Readr’s presentation language to VReader, using the actual Readr implementation as its visual reference. One necessary EPUB cache-publication correction discovered during runtime validation is documented explicitly below. The baseline is `davidpovarsky/vreader`, branch `chatgpt/original-ui-ios26`, commit `64bff5b4251c303b7718cbd4f025bf949a64070a`. The implementation branch is `chatgpt/readr-interface`.

**Preservation means every existing capability, condition, menu action, route, setting, binding, accessibility identifier, side effect and data contract remains available.** A feature is not removed because Readr lacks an equivalent. A screen may receive Readr typography, surfaces, spacing and components while retaining VReader's complete content.

This is a source inventory and acceptance checklist, not a claim that every backend has been exercised. Runtime evidence belongs in the validation report. Existing capabilities that require configured credentials, downloads or compatible Apple hardware retain those prerequisites.

## Architecture boundaries

| Boundary | Preservation requirement | Source of authority |
| --- | --- | --- |
| App identity and storage | Keep bundle identity, existing SwiftData store, schema/migrations, file paths, UserDefaults keys and Keychain entries | `vreader/App/VReaderApp.swift`, `vreader/Models/`, `vreader/Services/PersistenceActor*` |
| Import | Keep supported extensions, file URL import, fingerprinting, duplicate policy and Kindle conversion | `vreader/Services/Import/`, library importer chain |
| EPUB | Keep Readium for paged EPUB and the existing continuous-scroll host for scrolling; preserve position handoff | `ReaderContainerView.engineReaderView`, `ReaderEngine`, `ReaderPositionHandoff` |
| TXT and Markdown | Keep native TextKit hosts, large-file chunking, chapter detection and source UTF-16 coordinates | TXT/MD hosts, bridges and view models |
| PDF | Keep PDFKit, unlock flow, page locators and annotation adapters | PDF host and bridges |
| Existing Kindle | Keep Foliate for previously imported AZW3/MOBI and libmobi conversion for new imports | Foliate host, importer and converter |
| Persistence | Keep books, positions, notes, highlights, bookmarks, collections, chat sessions and translation caches | `Models/`, persistence actor extensions |
| Search | Keep full-text indexing, CJK behavior, lexical/semantic hybrid search, exact navigation and source provenance | `Services/Search/`, `Features/AIAgent/Semantic/` |
| AI | Keep provider profiles, streaming, scopes, native Apple tools, MCP, permissions, OCR and model download/indexing | AI services, feature core, settings view models |
| Reader communication | Keep notification names, payloads, reader-token isolation, callbacks and cancellation | `ReaderNotifications.swift`, coordinators and observers |
| User reading appearance | Keep all five reading themes and every stored font/layout/background preference | `ReaderThemeV2`, `ReaderSettingsStore`, per-book overrides |
| Synchronization and backup | Keep WebDAV profiles, selective restore, lazy download and archive contracts | Backup/sync services |
| Android | No changes to Android code, identity/backup contracts or Android release settings | `android/`, `contracts/` |

New styling should be scoped to presentation tokens/components. It must not rewrite a model or service to make a view easier to build. In particular, changing the application shell palette must not silently replace the user's reading theme or typography preference.

### DEBUG fixture-bootstrap correction found during Mac validation

The new runtime lane exposed an existing launch deadlock when a disk-backed
fixture was seeded twice. Main-actor app initialization waited synchronously
for seeding; clearing fixtures called production deletion, which awaited the
main-actor AI runtime. The correction is confined to the existing `#if DEBUG`
block in `App/TestSeeder.swift`: a persistence-actor helper clears fixture
books and their dependent fixture records without awaiting a runtime that
has not mounted. Production `deleteBook`, its notifications, AI cleanup,
deletion-service implementations and user-data migration contracts remain unchanged.
This explicit test-harness exception is recorded separately from the
presentation changes and the EPUB correction below; the Release exclusion gate verifies
that the fixture surface is absent from the packaged app.

### Production EPUB cache-publication correction — bug #376

Runtime verification exposed concurrent writes to the same EPUB cache. The
reader and eager TOC use independent parsers, while an imported book can become
visible before the importer’s detached pre-extraction finishes. Two published
write-site corrections address those active paths:

| Commit | Exact correction | Negative proof |
| --- | --- | --- |
| `71af273d15c761412a9cd964e92e989674256917` | `ZIPReader.extractEntry` writes with `options: .atomic` | At `98dff323`, 15 tests ran and only the deterministic held-reader mixed-byte assertion failed |
| `e9cd2441fe5f3e83563b05e2674c794e0a943894` | The same option on `ZIPReader.extractAll`’s destination write | At `1e1cbe933`, 16 tests ran and only the bulk held-reader assertion failed; the first corrected path stayed green |

The corrections preserve entry bytes, decompression, path validation,
directory creation, returned URLs, error propagation, parser algorithms,
cache keys, engine selection and user actions. The importer and pre-extractor
are themselves unchanged. `extractEntries(matching:)` has no app/test caller
and remains byte-identical; this is not a redesign of that unused method or a
claim to repair an already-corrupt cache.

Current application-source changes comprise **157 paths**: **155 presentation
files, one DEBUG fixture-reset file and one production Services correctness
exception** containing two modified lines. All 954 tracked application Swift
files produce digest
`62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0`.
The independent normalized Mac comparison at 2026-11-29T00:59:21.251728Z
matched all 954 files with zero mismatches. Both atomic corrections and the
new container modifier remain in the comparison; only the eight existing
build-compatibility files are normalized in memory across nine exact patterns.

Models, view models, persistence/schema/preferences, all seven reader-routing
contracts and the project specification remain unchanged. The complete
[source audit](SOURCE_AUDIT_2026-11-29.md) identifies each exception separately.
The complete correction passed 29/29 focused tests and a genuine cold first
open on e9cd2441 without retry. The full interface/build acceptance results
belong in [VALIDATION.md](VALIDATION.md).
The concurrent integration invokes eight parsers plus real import
pre-extraction; the latter may legitimately return at its existing sentinel
check. Separate held-reader cases provide deterministic proof for each writer.

### Reader-container presentation boundary — modal accessibility

The additional presentation file is `ReaderContainerView.swift`. Commit
`0b10515f7c201c3f83043b734ca7acb0da5487df` adds exactly one line after its
existing engine-content Group:
`accessibilityHidden(showMorePopover && isChromeVisible)`. It uses the same
condition that already displays More. The engine remains constructed; its
routing, lifecycle, gestures, callbacks and stored state are unchanged.

The controlled baseline exposed six correctly identified, visible buttons
with invalid reported hit targets. On the corrected app, all six become
hittable while the underlying reader becomes nonhittable. Diagnostic14b and
the final15 EPUB acceptance case passed native Book details navigation,
native sheet dismissal, outside-card backdrop dismissal and reader restoration.
The native XCTest hierarchy still contains the reader wrapper; no node-removal
or manual VoiceOver claim is made. All original strict tests remain, with
additional lifetime checks in test-only 666ee77b. The current full acceptance and its scope are recorded separately in
[VALIDATION.md](VALIDATION.md).

### Presentation boundary — current-window bar insets

Commit `2c0c1fa7b9cfa8f5be722decde680e4144838299` changes exactly three
existing presentation files: `ReadrDesign.swift`, `ReaderTopChrome.swift`
and `LibraryNavBar.swift`. A transparent UIKit probe measures the specific
bar's attached window top safe area and the system's horizontally adaptive
layout margins. The bar uses the greater of those margins and its original
design padding, mapped to leading/trailing in RTL. The reader's top filler
receives the local window value after its first measurement. The library's
existing top layout is unchanged.

The probe is noninteractive and excluded from accessibility. Main-queue
delivery is coalesced and guarded against detached/replaced windows. No global
resolver, scene delegate, engine content inset, service, model, stored
preference, callback, identifier or route changed. Both bar builders retain
their original actions and availability conditions.

The independent 2026-11-29T02:42:43.824421Z proof compares all **954** published
app Swift files to the Mac build source at `5417477`, after the exact eight
existing CI compatibility file rewrites. It reports **zero mismatches**, app
tree `578ad30e414e93834edef96cd359264df8455aa9`, and published/normalized
SHA-256 `ce0694bfa03307d782e249070ea6f749823638868475d4f801ee432280fa1eb4`.
The subsequent harness-only `b0e716dc` retains that exact app subtree.
The original 511-case matrix and earlier digest remain historical results for
app `666ee77b`; current runtime evidence is in [VALIDATION.md](VALIDATION.md).

The source classification still totals **157 changed app paths**:
155 presentation files, the DEBUG fixture-bootstrap file, and the documented
two-write ZIPReader correction. The native-window regression is additive in
`ReadrInterfaceSmokeTests.swift`: the original 17,914-byte prefix and all 65
original assertion sites are unchanged. Four native-sheet predicates in the
new class were corrected for XCTest's screen-coordinate contract and require
actual destination transitions. Existing and new app toolbar 44 pt assertions
remain; no unscaled native-sheet hit region is claimed to have been measured.

Focused19 passed 1/1 with zero failures/skips on that exact app, finishing
2026-11-29T02:57:18Z. It proves loaded-document and restored-bar frame
preservation, actual 572 pt and 375 pt native windows, real Settings/Back/More/
Book details/Display routes, and restored wide-sidebar/list/sort/book state
without relaunching or reseeding after the baseline. It remains a separate
controlled case and is not added again to the final matrix's case count.
The full current-source matrix, Release and artifact acceptance have their
own recorded results.

## Library and source navigation

| Surface | Actions and states to retain | Existing implementation / identifiers |
| --- | --- | --- |
| Library root | Initial loading; empty; populated; pull-to-refresh; import error; navigation back from reader | `LibraryView`, `LibraryViewObservers`, `libraryLoadingIndicator`, `emptyLibraryState` |
| Top actions | Settings, search, grid/list, collections, OPDS catalogs, general AI chat, import | `LibraryNavBar`; `settingsToolbarButton`, `librarySearchToggleButton`, `viewModeToggle`, `collectionsToolbarButton`, `opdsCatalogsToolbarButton`, `aiChatToolbarButton`, `importBooksToolbarButton` |
| Source selection | Local library, HebrewBooks, every saved OPDS catalog, unavailable-catalog recovery | `HomeSourceLayer`, `LibraryView.homeSourceSelection` |
| HebrewBooks | Search, grid/list, catalog loading/error/retry, selected PDF and download/open path | `HebrewBooksBrowserView`, HebrewBooks services |
| OPDS | Catalog list/add/edit/remove, credentials, nested feeds, search, book detail, acquisition/import | `OPDSCatalogListView`, `OPDSBrowserView`, `HomeCatalogBrowserView`, `OPDSEntryView` |
| Library filters | All books, reading, completed and collection filters; search query; counts | `LibraryFilterChips`, `LibraryContainerModel` |
| Sort and presentation | Existing sort options and persistence; grid/list toggle; section headings; continue-reading rail | `LibrarySortMenu`, `ContinueReadingRail`, `LibrarySectionHeader`, preference store |
| Book card and row | Cover, title, author, format, progress, cloud/file availability, update and translation status | `BookCardView`, `BookRowView`, `BookCoverArtView`, `LibraryCardTranslateBadge` |
| Book opening | Local open; remote download; retry/failure/missing-remote behavior; current reader route | `LibraryView+Body`, `BookDownloadSheet`, `LibraryViewObservers` |
| Book context menu | Info; Share when local; Set Cover; Remove Cover when custom; Add to Collection submenu; Delete confirmation | `LibraryView+Body.bookContextMenu`; `addToCollectionMenu`, `bookRowDelete_*` |
| Collections | List/create/rename/delete, select filter, membership changes and refresh | Collection views, persistence callbacks |
| Import | EPUB/PDF/TXT/MD/AZW3/MOBI and generic data; external file URLs; duplicate/error feedback | `LibraryView.importableTypes`, `LibraryViewSheets`, app URL router |
| Book information | Existing metadata fields and edit/save/cancel behavior | `BookInfoSheet` |
| General AI | Cached session across sheet openings, provider readiness and streaming/cancel | `LibraryView.resolvedGeneralChatVM`, `AIChatView`, `aiChatDoneButton` |

## Reader controls and menus

| Surface | Actions and states to retain | Existing implementation / identifiers |
| --- | --- | --- |
| Top chrome | Back to library, title, bilingual status pill, search, bookmark, More | `ReaderTopChrome`; `readerBackButton`, `readerTitleLabel`, `readerBilingualPill`, `readerSearchButton`, `readerBookmarkButton`, `readerMoreButton` |
| Bottom chrome | Progress scrubber, current/chapter/book position, reading metrics, Contents, Notes, Display, AI | `ReaderBottomChrome`, `ReaderScrubber`, `ReaderMetricsReadout`; `readerContentsButton`, `readerNotesButton`, `readerDisplayButton`, `readerAIButton` |
| Chrome behavior | Existing show/hide gesture, safe-area rules, hit areas, disabled states and capability gates | Format hosts, `ReaderBottomOverlay`, chrome contracts |
| More: Read aloud | TTS capability gate, play/pause state and start action | `ReaderMoreMenuRow.readAloud`, `readerMoreReadAloud` |
| More: Auto-turn | Existing switch and interval state | `ReaderMoreMenuRow.autoTurnPages`, `readerMoreAutoTurn` |
| More: Bilingual | Off/on/unavailable states, configure-provider route and current target language | `ReaderMoreMenuRow.bilingual`, `readerMoreBilingual` |
| More: Translation settings | Conditional entry when enabled; existing target/granularity/provider configuration | `ReaderMoreMenuRow.translationSettings`, `readerMoreTranslationSettings` |
| More: Re-translate | Conditional chapter entry, provider selection, progress/cancellation/error and resulting refresh | `ReaderMoreMenuRow.reTranslateChapter`, `ReTranslatePickerSheet` |
| More: Book details | Metadata, cover, time statistics and whole-book translation action | `BookDetailsSheet`, `readerMoreBookDetails` |
| More: Share book | Existing system share sheet and source file | `readerMoreShareBook`, share coordinator |
| More: Export annotations | Existing annotations sheet/export formats | `readerMoreExportAnnotations`, `HighlightsSheet` |
| TTS controls | Play/pause, stop, speed label and slider, highlight/follow behavior | `TTSControlBar`; `ttsPlayPauseButton`, `ttsStopButton`, `ttsSpeedSlider` |
| Fixed-layout / unavailable formats | PDF password prompt and error retry; existing unsupported-feature states | `PDFPasswordPromptView`, reader error states |
| Selection actions | Highlight colors, note, translate, ask AI, read, copy and dictionary where offered | Selection popover/router; `selectionPopoverNote`, `selectionPopoverTranslate`, `selectionPopoverAskAI`, `selectionPopoverRead` |
| Existing highlight actions | Color changes, note edit, copy, deletion confirmation and navigation | Highlight popover/presenter/coordinator |
| Bilingual presentation | Inline text mapping, per-format rendering, PDF panel states, retry, status pill and banners | Existing bilingual views and host extensions |

`ReaderChromeButton`, `ReaderMoreMenuRow` and `SelectionPopoverActionRow` are behavior contracts. The visual views may change; the case lists, notification routing, capability filters and identifiers remain stable.

## Contents, annotations, search and details

| Surface | Actions and states to retain | Existing implementation |
| --- | --- | --- |
| Contents | Chapter hierarchy, current-chapter state, tap navigation, Contents/Bookmarks tabs | `TOCSheet`, `AnnotationsSheetRoute` |
| Bookmarks | Create, list, navigate, edit where supported and remove with original confirmation | Bookmark view models and annotations sheets |
| Annotations review | All/Highlights/Notes/Bookmarks filters, grouped content and empty states | `HighlightsSheet`, `AnnotationStreamBuilder` |
| Annotation row | Navigate, Edit, Copy, Delete, inline delete confirmation and swipe action | `NotesActionMenu`, `NotesRowState`, `NotesSwipeActions` |
| Note editing | Existing text editor, save/cancel and persistence/error behavior | `AddNoteSheet`, `AnnotationEditSheet`, note editor |
| Export/import | Markdown, JSON and VReader JSON, existing share/import routes | Annotation exporter/importer and sheet actions |
| Reader search | Query, scope, indexing/loading/empty/error states, grouped hits, exact navigation, highlights | `SearchView`, `SearchBar`, `SearchResultsGroupedList`, search coordinator |
| Book details | All metadata and time rows, share action, whole-book translation and status | `BookDetailsSheet`, metadata/action/time rows, `TranslateBookActionRow` |
| Reading statistics | Time windows/custom range, totals/chart/streak/per-book rows and open-book flow | `ReadingDashboardView` and stats components |

## Display and application settings

| Surface | Settings and routes to retain | Existing implementation |
| --- | --- | --- |
| Reader themes | Paper, Sepia, Dark, OLED and Photo; current selection and preview | `ReaderSettingsPanel.themePickerThemes` |
| Custom background | Enable, image picker, removal, per-theme file, error handling and live revision | `ReaderSettingsPanel`, `ThemeBackgroundStore` |
| Layout | Existing scroll/paged control, page-turn animation, auto-turn capability gate and interval | `ReaderSettingsPanel`, existing setting bindings |
| Typography | Font size, line spacing, all font families, CJK spacing and preview | Display sections, `SettingsSliderRow`, `TypefacePillToggle` |
| Chinese conversion | Original/simplified/traditional controls and supported-format explanation | Chinese conversion section and gates |
| Per-book settings | Enable local override, inherited values, synchronized updates | Per-book section and store |
| App profile / statistics | Book count, monthly reading and Stats route | `SettingsProfileCard`, `SettingsStatsPresenter` |
| Cloud & Sync | WebDAV backup/restore and book-source management | `settingsWebDAV`, `settingsBookSources` |
| AI | Provider list and advanced AI assistant settings | `aiProvidersNavLink`, `aiAgentSettingsNavLink` |
| Reading | Replacement rules and HTTP TTS | `settingsReplacementRules`, `settingsHTTPTTS` |
| Support | Diagnostics, help/feedback and version | `settingsDiagnostics`, `settingsHelpFeedback`, `settingsVersion` |
| WebDAV | Every profile field, secure credential, add/edit/delete, connection test, backup, restore/selective restore, progress/cancel/retry | WebDAV views and unchanged view models |
| Book sources | Add/import/edit/delete source, search, chapter list, source reader and update path | `Views/BookSource/` |
| Replacement rules | CRUD, enable/order/scope and error states | `ReplacementRulesView` |
| HTTP TTS | Existing endpoint/auth/template/provider options and test flow | `HTTPTTSSettingsView.swift` |
| Diagnostics | Level filters, search, copy entry, export/redaction and clear controls | `DiagnosticsLogView` and associated views |

## AI feature parity

| Surface | Actions and states to retain | Existing implementation / identifiers |
| --- | --- | --- |
| Reader AI tabs | Summarize, Translate, Chat, selection and initial-tab routing | `AIReaderPanel`, `aiReaderTabPicker` |
| Chat context | Section/chapter/book-so-far/whole-book scopes, scope descriptions, annotation-source selection | `ChatContextBar`, `ChatScopeMenu`, `ChatSourcesMenu` |
| Whole-book context | Armed/reading/ready/partial/failure states, coverage disclosure, cancellation and composer gating | Whole-book retrieval views and existing view model |
| Chat composer | Multiline input, keyboard/focus behavior, send, stop, disabled states and draft | `AIChatView+Composer`; `chatInputField`, `chatSendButton` |
| Messages | User/assistant distinction, Markdown, streaming, errors/retry/copy and source citations | `AIChatMessageRow`, existing response renderer |
| Sessions | New, switch, inline rename, delete, current title, persisted history | `ChatSessionBar`, `ConversationsSheet` |
| Sources | Navigable book locators, ahead-of-position badges, OCR/MCP provenance and external/non-navigable variants | `ChatCitationRow`, `ChatSourceResultCard` |
| Tool activity | Expand/collapse, per-tool progress/result/error and cancellation | `ChatToolActivityCluster`, `ChatToolCallRow` |
| Confirmation | Deny, allow once and always allow only when eligible; destructive restrictions | `ChatActionConfirmationCard`; `confirmDenyButton`, `confirmAllowOnceButton`, `confirmAlwaysAllowButton` |
| Providers | Anthropic/OpenAI-compatible profiles, endpoint/model/key, active provider, add/edit/delete and connection test | Provider views and unchanged draft/profile models |
| Agent controls | Agentic tools toggle, OCR toggle and MCP list entry | `AIAgentSettingsView`; `agenticToolsToggle`, `ocrToggle`, `mcpServersNavLink` |
| Permissions | Read-ahead mode; current/other books; navigation; write/modify annotations; external network; destructive confirmation | `AIPermissionSettingsSection`, `readAheadPicker`, `deletePermissionRow` |
| Semantic model | Enable search; model states/progress/download/remove; rebuild library index, cancel and status | `AISemanticModelSettingsSection`; `semanticSearchToggle`, `downloadModelButton`, `removeModelButton`, `rebuildLibraryIndexButton`, `cancelLibraryIndexingButton` |
| Apple AI | Backend choice, mode, availability and Private Cloud Compute consent | `AIFoundationModelsSettingsSection`; `aiBackendChoicePicker`, `appleAIModePicker`, `pccConsentToggle` |
| MCP profiles | Name/endpoint/auth/token, test/save/cancel, enabled toggle, connection states and removal | MCP list/editor/status views; existing field/action identifiers |
| Summary / Translation | Language selection, regeneration/cancel/copy, current selection and chapter/whole-book context | `AISummaryTabView`, language components, `TranslationPanel` |

## Validation plan

### Source and build checks

1. Compare the implementation branch against the exact baseline SHA; investigate every changed file outside presentation, documentation, tests and necessary build configuration.
2. Confirm `Models/`, view models, agent engine/tool/document/OCR/semantic/MCP layers, schemas and existing data keys remain unchanged. Account for the `ZIPReader` atomic-publication corrections explicitly; all other published service implementations must match baseline.
3. Compare chrome action cases, notification names, callback arguments, conditional gates and accessibility identifiers against baseline.
4. Compile the actual application with its real package graph on the Mac. A style-only or package-free target does not substitute for this.
5. Run relevant existing test suites through `scripts/run-tests.sh` with an explicit simulator UDID and bounded watchdog. Never drive the same simulator while that test job is active.

### Existing regression suites to prioritize

- Library/container/row/card and `LibraryContainerModel` tests; home-source tests.
- `ReaderChromeButtonContractTests`, `ReaderBottomChromeTests`, `ReaderMoreMenuRowTests`, `ReaderMoreMenuBilingualTests`, `ReaderMoreMenuTranslationSettingsTests`, `ReaderMorePopoverTTSGateTests`.
- `ReaderSettingsPanel*Tests`, `SettingsSliderRowTests`, `SettingsIconRowTests`, `SettingsProfileCardTests`, `SettingsViewStatsHandoffTests`, `AISettingsSectionRestyleTests`.
- `ChatScopeSelectionTests`, composer/context/citation/session tests and AI feature settings/confirmation tests.
- UI suites for library populated/empty/dark mode/dynamic type/touch targets; navigation; Display typography/themes; annotations and search.
- Existing verification suites for Readium rendering, Contents/Notes, bilingual/AI, TTS, collections, export, OPDS and WebDAV as their prerequisites permit.

Tests that pin the old decorative color or font may need their expected **visual** values updated to the documented Readr reference. Action assertions, persistence assertions, capability checks and source-coordinate assertions must not be relaxed.

### Recorded source evidence — 2026-11-27, 01:38 UTC

The checks below compare against the exact baseline `64bff5b4251c303b7718cbd4f025bf949a64070a`. They establish source preservation. They do **not** establish that the redesigned application has compiled or run.

| Checkpoint | Scope | Result |
| --- | --- | --- |
| Initial published snapshot `cd6fad74d53b5de627e937c007b8d2370335d275` | 86 changed production Swift files | No protected engine/model/service/host/router/presenter files changed; no removed literal accessibility identifiers; all seven routing-contract files below are byte-identical |
| Final static pass after the remaining reader surfaces, Dynamic Type conversion and final header/badge corrections | Working tree based on `cd6fad74d53b5de627e937c007b8d2370335d275`; 154 changed production Swift files, including the new `ReadrTypographyStyle.swift` | All app changes remain in presentation paths (`Views/`, AI `UI/` and AI `Settings/`); no protected engine/model/service/host/router/presenter changes; no Android or shared-contract changes |
| Accessibility inventory | Existing modifier arguments, custom component identifier arguments and identifier constants in changed app sources | All 404 pre-existing expression occurrences retained; 409 after additions. The narrower literal-ID inventory retains all 351 existing entries, with 356 after additions |
| Bindings | Existing `$property` and `$property.member` binding expressions in changed app sources | No removed binding-expression occurrences |
| Reader behavior seams | 42 individually extracted behavior blocks compared byte for byte | All 42 match baseline; details below |
| Callback and event review | Changed lines involving callbacks, tasks, notifications, disabled gates, sheet/alert presentation, state and persistence | Existing behavior retained. Responsive library/reader controls forward the existing callbacks; new sidebar actions use the existing state/bindings |
| Typography context review | New `readrSerif` / `readrSans` view modifiers and retained Font-valued contexts | TOC filter prompt remains `Text`; attributed search snippets use a scaled system-serif `Font`; concatenated bilingual text retains `Text`-returning font modifiers; metadata retains monospaced values |
| Whitespace | `git diff --check` | Passed |

The working-tree checkpoint is identified explicitly because it was audited before the final commit. The validation report and final commit identify the published revision; source checks must be repeated if later changes touch a protected boundary.

The final recheck after the header/badge corrections repeated all identifier, binding, protected-file, seven-contract and 42-block comparisons with the same passing results. SHA-256 of the 154 audited changed app files is `33363baf5f12f1d7e4216e72b39bdc9a35c83b3de2a998c0ad6b70066a935e3c` (sorted repository paths, each UTF-8 path + NUL + file bytes + NUL).

**Byte-identical routing-contract files:** `ReaderMoreMenuRow.swift`, `ReaderChromeButton.swift`, `ReaderNotifications.swift`, `SelectionPopoverActionRow.swift`, `ReaderMorePopoverParts.swift`, `AnnotationsSheetRoute.swift`, and `SearchViewActions.swift`.

The 42 exact reader-block comparisons cover:

| Area | Unchanged blocks |
| --- | --- |
| Book details | Metadata, action and reading-time row builders; action-row, metadata-row and reading-time-row models |
| Display settings | All-theme list and theme labels; Chinese-conversion format gate; per-book load/save/delete/synchronization; live preview text and selected reading-font resolution |
| Display controls | Slider progress, quantization, value conversion, track width and coordinate mapping; typeface selection predicates/writes; UIKit segmented-control creation, update, segment reconciliation, coordinator and selection callback; toggle action |
| Reader chrome | Persisted reading-metrics resolution/write; bottom toolbar notification/symbol/label maps; bilingual-pill visibility and language resolution |
| More menu | Bilingual state gate, resolved capability-gated rows, unavailable-state predicate, book-key/title notification payload and post-before-close order |
| Progress and TTS | Scrubber drag/clamp/snap/seek callback; TTS rate-to-label conversion |
| Highlights | Stored highlight color resolver, including legacy/unknown fallback |

The reader header also keeps the host's existing menu-anchor contract: a single 44 pt row plus 4 pt bottom padding fits beneath the unchanged `safeAreaTop + 56` anchor. Compact bilingual/catalog actions retain their existing callbacks and accessibility identities in 44 pt icon targets; regular width retains the full pills. This is a layout calculation, not a substitute for the simulator checks below.

The reader's appearance-specific test updates are limited to the deliberately changed sheet surfaces, neutral TOC ink and contrast-safe Display labels. Existing action, composition, persistence and contrast-threshold assertions were not weakened. The light destructive color is strengthened to `#B23D37` so it remains legible on the warmer sepia sheet; dark themes use `#E88F8F`. Stored reading themes, font options and preview behavior remain unchanged.

### Historical runtime checkpoint — before Mac access was recovered

This paragraph records the initial 2026-11-27 checkpoint, when there was **no new Xcode compilation, executed unit/UI test result, simulator screenshot or IPA for the redesign**. SSH access was subsequently recovered through the user's existing hosts, full builds were executed and the acceptance runs began. See [the current validation record](VALIDATION.md) for actual results and remaining gates; the following blockers are historical, not the current Mac-access status.

The initial observed execution blockers were:

- The repository's [unsigned build workflow page](https://github.com/davidpovarsky/vreader/actions/workflows/build-unsigned-ipa.yml) reports that Actions workflows are disabled on the fork because of its Actions usage. The available browser session is signed out, with no authenticated run/re-enable action. Snapshot `cd6fad74d53b5de627e937c007b8d2370335d275` has zero Actions runs and zero check runs; there is no redesign run URL to cite.
- The available execution paths did not expose a usable connection to the user's new Mac. A bounded, read-only SSH check to a historical Mac address timed out; that address was not confirmed as the new server. No local Xcode/Swift compiler is available. This does not establish that the new Mac itself is unavailable.
- Historical successful run `38175657232` belongs to baseline `64bff5b4251c303b7718cbd4f025bf949a64070a` and is not evidence for the redesign.

The matrix below defines the desired coverage; it is not an assertion that every item has executed. The current validation record distinguishes completed compilation, regression and visual checks from environment-limited operations. Credentialed external services and eligible Apple AI hardware retain their existing environment prerequisites.

### Runtime matrix

- iPhone compact portrait and landscape; iPad regular width, portrait/landscape and narrow split-screen.
- Light and dark appearance; default and accessibility Dynamic Type; English LTR and Hebrew RTL.
- Empty library plus populated library, long titles/authors, missing covers, mixed formats, remote-only and failed-download rows.
- Open representative EPUB/TXT/Markdown/PDF/Kindle books, navigate, change display, add bookmark/highlight/note, close and reopen to check persistence.
- Enter every existing top-level menu and settings destination. Verify no action becomes clipped or unreachable in compact or RTL layouts.
- AI configured/unconfigured, streaming/cancel, context and source menus, session history, permission confirmation, MCP and model settings.
- Preserve and report environment-limited checks honestly (real external credentials, model weights, eligible Apple AI hardware). Do not label an unexercised backend as verified merely because the new interface compiles.

## Branch divergence note

The separately existing `chatgpt/native-ios-shell` branch contains a different shell experiment. It is not the AI-feature baseline and is not merged wholesale by this redesign. The baseline already includes HebrewBooks, home catalog navigation, provider draft sessions and advanced AI surfaces. Porting an unrelated branch wholesale could regress these additions; presentation changes are applied directly to the selected AI branch instead.
