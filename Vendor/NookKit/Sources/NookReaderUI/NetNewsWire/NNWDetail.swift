import NookKit
import SwiftUI
import WebKit

struct NNWDetail: View {
    let store: ReaderStore
    let article: Article
    @AppStorage("markReadOnOpen") private var markReadOnOpen = true
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            switch store.readerContentState(for: article) {
            case .loading:
                ReaderLoadingPlaceholder()
            case .ready(let html):
                page(html)
            case .failed, .gone:
                ReaderUnavailableNotice(
                    reason: store.readerContentState(for: article) == .gone ? .gone : .notExtracted,
                    onRetry: { store.retryReaderContent(for: article) },
                    onOpenOriginal: { openURL(article.url) },
                    onDelete: { store.deleteArticle(articleID: article.id) }
                ).padding()
                page(feedBody)
            case nil:
                if store.usesReaderContentByDefault || store.isOfflineSaved(article.id) {
                    ReaderLoadingPlaceholder()
                } else {
                    page(feedBody)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("nnwReader")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: article.url)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                NNWStatusActions(store: store, article: article)
                Spacer()
                if store.isOfflineSaved(article.id) {
                    Button(String(localized: "Remove Download", bundle: .module), systemImage: "arrow.down.circle.fill") {
                        store.removeOffline(article.id)
                    }
                } else {
                    Button(String(localized: "Save Offline", bundle: .module), systemImage: "arrow.down.circle") {
                        store.saveOffline(article)
                    }
                }
                Link(destination: article.url) {
                    Label(String(localized: "Open Original", bundle: .module), systemImage: "safari")
                }
            }
        }
        .task(id: article.id) {
            store.retainArticle(id: article.id)
            store.recordRecentlyOpened(articleID: article.id)
            if markReadOnOpen { store.markArticleOpened(articleID: article.id) }
            store.ensureReaderContent(for: article)
        }
    }

    private var feedBody: String {
        article.contentHTML ?? NativeArticleTranslator.plainBodyHTML(article.bodyParagraphs)
            ?? NativeArticleTranslator.plainBodyHTML([article.summary]) ?? ""
    }

    private func page(_ html: String) -> some View {
        NNWPage(store: store, article: article, html: html)
    }
}

private struct NNWPage: UIViewRepresentable {
    let store: ReaderStore
    let article: Article
    let html: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var direction

    func makeCoordinator() -> Coordinator { Coordinator(store: store, id: article.id) }

    func makeUIView(context: Context) -> NNWArticleWebView {
        let view = NNWArticleWebView()
        view.navigationDelegate = context.coordinator
        view.scrollView.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: NNWArticleWebView, context: Context) {
        let coordinator = context.coordinator
        guard coordinator.source != html || coordinator.size != dynamicTypeSize || coordinator.direction != direction else { return }
        coordinator.save(view.scrollView)
        coordinator.restored = false
        coordinator.awaitingInitialNavigation = true
        coordinator.source = html
        coordinator.size = dynamicTypeSize
        coordinator.direction = direction
        coordinator.navigation = view.loadHTMLString(document, baseURL: article.url)
    }

    static func dismantleUIView(_ view: NNWArticleWebView, coordinator: Coordinator) {
        coordinator.save(view.scrollView)
        view.navigationDelegate = nil
        view.scrollView.delegate = nil
        view.stopLoading()
    }

    // Shared/Article Rendering/template.html, with host metadata substituted once.
    // The local reader never runs feed scripts or accepts automatic navigations.
    private var document: String {
        let feed = store.feed(for: article.feedID)
        let font = UIFont.preferredFont(forTextStyle: .body).pointSize
        let css = NNWStyle.css.replacingOccurrences(of: "[[font-size]]", with: String(Double(font)))
        let url = escaped(article.url.absoluteString)
        let feedName = escaped(feed?.displayTitle ?? article.url.host() ?? "")
        let byline = escaped(article.authors.joined(separator: ", "))
        return """
        <!doctype html>
        <html dir="\(direction == .rightToLeft ? "rtl" : "ltr")"><head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https: data:; media-src https:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
        <style>\(css)</style></head><body>
        <header class="headerContainer">
        <table cellpadding=0 cellspacing=0 border=0 class="headerTable">
        <tr><td class="header leftAlign"><a class="feedlink" href="\(escaped(feed?.siteURL.absoluteString ?? article.url.absoluteString))">\(feedName)</a><br />\(byline)</td></tr>
        </table>
        </header>
        <article>
        <div class="articleTitle" dir="auto"><h1><a href="\(url)">\(escaped(article.title))</a></h1></div>
        <div class="articleDateline"><a href="\(url)">\(escaped(article.publishedAt.formatted()))</a></div>
        <div id="bodyContainer" class="articleBody" dir="auto">\(html)</div>
        </article></body></html>
        """
    }

    private func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, UIScrollViewDelegate {
        let store: ReaderStore
        let id: Article.ID
        var source: String?
        var size: DynamicTypeSize?
        var direction: LayoutDirection?
        var navigation: WKNavigation?
        var restored = false
        var awaitingInitialNavigation = false

        init(store: ReaderStore, id: Article.ID) {
            self.store = store
            self.id = id
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            if action.navigationType == .linkActivated, let url = action.request.url,
               ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                await UIApplication.shared.open(url)
                return .cancel
            }
            guard awaitingInitialNavigation, action.navigationType == .other,
                  action.targetFrame?.isMainFrame == true else { return .cancel }
            awaitingInitialNavigation = false
            return .allow
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard self.navigation === navigation else { return }
            webView.scrollView.layoutIfNeeded()
            restore(webView.scrollView)
        }

        private func restore(_ scroll: UIScrollView) {
            let fraction = store.articleReadingProgress(for: id)
            let range = extent(scroll)
            if range > 0, scroll.bounds.height > 0, fraction.isFinite {
                scroll.contentOffset.y = CGFloat(min(1, max(0, fraction))) * range - scroll.adjustedContentInset.top
            }
            restored = (range > 0 && scroll.bounds.height > 0) || fraction == 0
        }

        private func extent(_ scroll: UIScrollView) -> CGFloat {
            scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.top + scroll.adjustedContentInset.bottom
        }

        func save(_ scroll: UIScrollView) {
            let range = extent(scroll)
            guard restored, range > 0, scroll.bounds.height > 0 else { return }
            let value = Double((scroll.contentOffset.y + scroll.adjustedContentInset.top) / range)
            if value.isFinite { store.setArticleReadingProgress(min(1, max(0, value)), for: id) }
        }

        // A collapsed detail column can finish loading before it gets a viewport.
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            if !restored, let web = scrollView.superview as? WKWebView, !web.isLoading {
                restore(scrollView)
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { save(scrollView) }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate { save(scrollView) }
        }
        func scrollViewDidScrollToTop(_ scrollView: UIScrollView) { save(scrollView) }
    }
}
