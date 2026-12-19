# Article reader interfaces

Upstream [Yuedu-reader](https://github.com/CHANG-JUI-LIN/Yuedu-reader/tree/cba03375ad378a69479ab37d89fd5f88970a0bcc/Modules) is pinned at cba03375ad378a69479ab37d89fd5f88970a0bcc under [MPL 2.0](Yuedu-LICENSE.txt). Adapted files remain under the same license. The host builds these files in the NookReaderUI SwiftPM target, not in a second application.

| Upstream | Integrated source under Vendor/NookKit/Sources/NookReaderUI/YueduRSS | Host adaptations |
|---|---|---|
| Modules/Features/RSS/RSSListView.swift | RSSListView.swift | Original smart and local sections, disclosure cards, source and folder rows and toolbar. Native Nook feed management, OPML, and the shared save-link sheet replace the upstream database and import services. |
| Modules/Features/RSS/RSSFeedView.swift and Modules/Services/RSS/RSSModels.swift | RSSFeedView.swift | Smart and per-feed timelines share the upstream list, row, swipe actions, filter and search. ReaderStore supplies article IDs, authors and favicon images. |
| Modules/Features/RSS/RSSArticleReaderView.swift and Modules/Services/RSS/RSSLinkRoute.swift | RSSArticleReaderView.swift | Original reader toolbar, WKWebView, Safari, find interaction and web URL validation. ReaderStore owns extraction, retry, offline and position. Only http and https destinations open in Safari. |
| Modules/Services/RSS/RSSUtilities.swift | RSSUtilities.swift | Original renderer template and CSS derived from NetNewsWire. An isolated WebKit client script reconstructs allowed HTML from inert text, with system TLS, no page scripts, no form or frame loads. |

LibraryView installs the source adapter before loading books. ContentView pushes RSSListView on the existing Sources stack. Tabs remain present for subscriptions. The host applies hidesRootTabBar and keepsRootTabSidebarAway to timelines and article detail. ArticleWorkspace routes the alternative Nook and NetNewsWire interfaces outside the tab hierarchy. All routes use ReaderStore.shared.

Settings → Reading → Article reading controls interface and extraction. Source rules require a feed assignment, with a visible failure on missing or invalid output. Existing downloads take priority when opened. Refresh explicitly requests extraction again. Reading position is a fraction of scrollable extent keyed by the original article ID. The legacy parser and feed preference remain readable without rewriting library data.

The default-route UI test requires a fresh synthetic test container. It uses no interface override. Nook-specific regression cases request Nook through the launch argument domain. UI results require the integrated product with the NetNewsWire and source-rule commits.
