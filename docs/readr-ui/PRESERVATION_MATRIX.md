# VReader interface preservation matrix

## Scope and baseline

This redesign replaces presentation only, using the actual Readr implementation as its visual reference. The baseline is `davidpovarsky/vreader`, branch `chatgpt/original-ui-ios26`, commit `64bff5b4251c303b7718cbd4f025bf949a64070a`. The implementation branch is `chatgpt/readr-interface`.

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
| HTTP TTS | Existing endpoint/auth/template/provider options and test flow | `HTTTSSettingsView` (`HTTPTTSSettingsView.swift`) |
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
2. Confirm `Models/`, service implementations, view models, agent engine/tool/document/OCR/semantic/MCP layers, schemas and existing data keys remain unchanged.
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
