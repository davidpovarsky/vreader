# Article reader interfaces

Upstream [Yuedu-reader](https://github.com/CHANG-JUI-LIN/Yuedu-reader/tree/cba03375ad378a69479ab37d89fd5f88970a0bcc/Modules) is pinned at cba03375ad378a69479ab37d89fd5f88970a0bcc under [MPL 2.0](Yuedu-LICENSE.txt). Adapted files remain under the same license. The host builds these files in the NookReaderUI SwiftPM target, not in a second application.

| Upstream | Integrated source under Vendor/NookKit/Sources/NookReaderUI/YueduRSS | Host adaptations |
|---|---|---|
| Modules/Features/RSS/RSSListView.swift:34-853 | RSSListView.swift | Original page, sections, row menus, swipe and accessibility actions, delete confirmation, OPML import and export flow. The page is named RSSListPage; RSSListView is the host's wrapper that keeps it from being drawn again for each new host closure. ReaderStore replaces RSSStore. Left out: Legado JSON, the iOS 17 menu choosers, feed metadata backfill. Added: Save Web Article. |
| Modules/Features/RSS/RSSListView.swift:856-1398 | RSSHomeComponents.swift | Original cards, rows, both toolbar menus and refresh bar. The refresh bar has a count only during import: ReaderStore reports none for a refresh. |
| Modules/Features/RSS/RSSListView.swift:1129-1807 | RSSSourceSheets.swift | Original AddRSSSourceSheet, AddRSSFolderSheet, RenameRSSFolderSheet, RSSSourceInfoSheet and RSSOPMLImportSheet. A failed add is shown in the sheet and adds nothing. |
| Modules/Features/RSS/RSSSourceEditSheets.swift | RSSSourceEditSheets.swift, RSSFeedOrder.swift | Original edit and organize sheets. The feed address is read-only because it is the feed's identity in ReaderStore. Order is kept on the device, outside the library. |
| Modules/SharedUI (DesignTokens, InterfaceEffects, Components, SettingsRows, SoftScrollEdgeStyle) | RSSDesignTokens.swift | The classic values of the tokens these screens use. |
| Modules/Features/RSS/RSSFeedView.swift, RSSFaviconView.swift | RSSFeedView.swift | Original smart and per-feed timelines, row thumbnails, bottom search, icon placeholder and category tabs. Tabs list the categories this feed's articles carry, since ReaderStore feeds have no Legado sections. |
| Modules/Features/RSS/RSSArticleReaderView.swift and Modules/Services/RSS/RSSLinkRoute.swift | RSSArticleReaderView.swift | Original reader toolbar, WKWebView, Safari, find interaction and web URL validation. ReaderStore owns extraction, retry, offline and position. The text runs behind the top bar (decision 0003). Only http and https destinations open in Safari. |
| Modules/Services/RSS/RSSUtilities.swift | RSSUtilities.swift | Original renderer template and CSS derived from NetNewsWire. An isolated WebKit client script reconstructs allowed HTML from inert text, with system TLS, no page scripts, no form or frame loads. |

LibraryView installs the source adapter before loading books. ContentView pushes RSSListView on the existing Sources stack. Tabs remain present for subscriptions. The host applies hidesRootTabBar and keepsRootTabSidebarAway to timelines and article detail. ArticleWorkspace routes the alternative Nook interface outside the tab hierarchy. NetNewsWire is hidden by ArticleInterface.offersNetNewsWire; see NetNewsWire-original-assessment.md. All routes use ReaderStore.shared.

Settings → Reading → Article reading controls interface and extraction. Source rules require a feed assignment, with a visible failure on missing or invalid output. Existing downloads take priority when opened. Refresh explicitly requests extraction again. Reading position is a fraction of scrollable extent keyed by the original article ID. The legacy parser and feed preference remain readable without rewriting library data.

The default-route UI test requires a fresh synthetic test container. It uses no interface override. Nook-specific regression cases request Nook through the launch argument domain. UI results require the integrated product with the NetNewsWire and source-rule commits.
