# Original Nook reader workspace — 2026-12-09

User-approved architecture: one VReader outer navigation shell; original Yuedu library views; original Nook reading surfaces; existing VReader/Readr book and PDF readers.

The NookKit read-only source lineage is commit 29def665f25b265ea896926a4702b9120540e5c8. MIT notice remains in Vendor/NookKit/LICENSE. NookReaderUI is a separate SwiftPM target using actual upstream ReaderView.swift (ReaderDetailView), ReaderCoachMarks.swift, HapticEngine.swift, AddFeedView.swift, and exact source sections from RootView.swift (ArticleList, ArticleRowView, DrawerSearch, ReaderPushingList, CompactSearchButton, TabBarChrome) and WelcomeTour.swift (TourFlags/TourCoordinator). Color assets use original scoped bundles. Nook's app entry, Plus account/publishing, app reset, and unrelated macOS-only functionality are not wired into the host. No dependency pin changes in the app graph.

The new first-party ArticleWorkspace is a host adapter, not a recreation of the article reader. It initializes the original ReaderStore local article storage lazily, supplies the original article list/reader and uses the original feed add, parser, offline and browser facilities. The outer LibraryView provides the system sidebar. Home's article action goes to this workspace instead of the prior conversion-first sheet. The existing book/PDF paths and old Markdown importer remain intact.

Acceptance status: both NookReaderUI and full vreader simulator target built successfully. Actual native route, compact/regular transitions, article state across area switches, all original source settings, article cards in home, direct Hanlin/notes/TTS, and RTL/visual verification remain outstanding. This is an isolated candidate, not a production merge or TestFlight release. Independent ROOT has separate ownership of narrow wave3 repair issues; do not apply duplicate fixes or admit the candidate before review.

## Original shell — 2026-12-21

ArticleWorkspace no longer has its own menus. It mounts the original shells and keeps only storage start-up, interface choice, size class, the mark-as-read delay and the save on leaving.

| Upstream (29def665, NookiOS) | Under NookReaderUI |
|---|---|
| RootView.swift:342-500 RegularShell, 731-1201 CompactShell | OriginalShell.swift |
| RootView.swift:1203-1439 LiquidGlassTabBar, TabBarInset | OriginalLiquidGlassTabBar.swift |
| RootView.swift:1441-1680 HomeTab, SortableSegmentedControl, StarredTab | OriginalHomeTab.swift |
| RootView.swift:1684-2093 FeedsTab, 2429-2790 Sidebar | FeedsTab.swift, ArticleSidebar.swift |
| SettingsView.swift | OriginalSettingsView.swift, OriginalReaderSettingsScreens.swift, OriginalFeedSettingsScreens.swift |
| NestSplash.swift TabGlyph | OriginalTabGlyph.swift |

Host additions: a Library button on each tab root and in the iPad columns, Save Web Article in the add menu, Article reading in Settings. Left out: publishing, sync folder, tutorial and starter picks, notifications, language, Reading Fit, AI Summary, translation engine, reset, About.

## Local persistence changes — 2026-12-27

Host addition `NookKit/ReaderSaveQueue.swift` keeps failed device and library writes pending in `ReaderStore.swift`. Preserve it when updating NookKit. The existing foreground exit hook flushes both queues. Shard encoding and the replica outbox are unchanged.
