// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/ — ReaderStore owns all data and extraction in this host.
import SwiftUI
import NookKit

import SafariServices
import WebKit

/// An absolute http(s) URL with a host — the only kind `SFSafariViewController`
/// accepts. Its initializer throws `NSInvalidArgumentException` for any other scheme
/// (Crashlytics c43ca927, 2.0.7), so `SafariView` takes this type instead of `URL`:
/// a link that has not been through `RSSLinkRoute` cannot reach it.
struct InAppWebURL: Hashable, Identifiable, Sendable {
    let url: URL

    var id: String { url.absoluteString }

    init?(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host?.isEmpty == false else {
            return nil
        }
        // "HTTPS://…" is a web URL too; hand Safari the canonical lowercase scheme
        // rather than rely on its scheme check being case-insensitive.
        if url.scheme == scheme {
            self.url = url
        } else {
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return nil }
            components.scheme = scheme
            guard let lowered = components.url else { return nil }
            self.url = lowered
        }
    }
}
struct RSSSafariView: UIViewControllerRepresentable {
    let url: InAppWebURL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url.url)
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
struct RSSArticleReaderView: View {
    let articleID: String


    private let store = ReaderStore.shared
    @State private var readerMode: RSSArticleReaderMode = .reader
    @State private var selectedURL: InAppWebURL?
    @State private var findRequestID: UUID?
    private var article: Article? { store.article(withID: articleID) }
    private var source: Feed? { article.flatMap { store.feed(for: $0.feedID) } }
    var body: some View {
        Group {
            if let article {
                RSSArticleWebReaderView(
                    document: document(for: article),
                    restoreScrollY: store.articleReadingProgress(for: article.id),
                    findRequestID: $findRequestID,
                    onScrollYChange: { scrollY in
                        store.setArticleReadingProgress(scrollY, for: article.id)
                    },
                    onOpenLink: { route in
                        selectedURL = route
                    }
                )
                // Host: the text also runs behind the top bar, whose buttons are glass; upstream cuts
                // it at the bar's edge. The web view keeps the article's start below the bar, which it does
                // only without upstream's `viewport-fit=cover`. Padding by `env(safe-area-inset-top)`
                // was tried instead: some loads still started behind the bar.
                .ignoresSafeArea(.container, edges: .vertical)
                .navigationTitle(navigationTitle(for: article))
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        Button {
                            store.toggleStarred(articleID: article.id)
                        } label: {
                            Label(
                                article.isStarred ? String(localized: "Unstar", bundle: .module) : String(localized: "Star", bundle: .module),
                                systemImage: article.isStarred ? "star.fill" : "star"
                            )
                        }

                        Button {
                            findRequestID = UUID()
                        } label: {
                            Label(String(localized: "Find in Article", bundle: .module), systemImage: "magnifyingglass")
                        }

                        Menu {
                            Button {
                                readerMode = readerMode == .reader ? .feed : .reader
                            } label: {
                                Label(readerModeToggleTitle, systemImage: readerModeToggleIcon)
                            }


                            Button {
                                if store.isOfflineSaved(article.id) { store.removeOffline(article.id) }
                                else { store.saveOffline(article) }
                            } label: {
                                Label(store.isOfflineSaved(article.id) ? String(localized: "Remove Download", bundle: .module) : String(localized: "Save Offline", bundle: .module),
                                      systemImage: store.isOfflineSaved(article.id) ? "trash" : "arrow.down.circle")
                            }
                            Button {
                                readerMode = .reader
                                store.refreshReaderContent(for: article)
                            } label: {
                                Label(String(localized: "Try Again", bundle: .module), systemImage: "arrow.clockwise")
                            }
                            if let articleRoute = InAppWebURL(article.url) {
                                ShareLink(item: articleRoute.url) {
                                    Label(String(localized: "Share", bundle: .module), systemImage: "square.and.arrow.up")
                                }
                                Button {
                                    selectedURL = articleRoute
                                } label: {
                                    Label(String(localized: "Open Original", bundle: .module), systemImage: "safari")
                                }
                            }
                        } label: {
                            Label(String(localized: "More", bundle: .module), systemImage: "ellipsis")
                                .labelStyle(.iconOnly)
                        }
                    }
                }
                .task(id: article.id) {
                    store.setRead(articleID: article.id, isRead: true)

                    store.selectedArticleID = article.id
                    store.recordRecentlyOpened(articleID: article.id)
                    store.ensureReaderContent(for: article)
                }
            } else {
                ContentUnavailableView {
                    Label(String(localized: "No articles", bundle: .module), systemImage: "newspaper")
                } description: {
                    Text(String(localized: "Reload", bundle: .module)).font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                }
            }
        }
        .sheet(item: $selectedURL) { url in
            RSSSafariView(url: url)
        }
    }
    private var readerModeToggleTitle: String {
        switch readerMode {
        case .feed:
            return String(localized: "Reader View", bundle: .module)
        case .reader:
            return String(localized: "Show Summary", bundle: .module)
        }
    }

    private var readerModeToggleIcon: String {
        switch readerMode {
        case .feed:
            return "doc.plaintext"
        case .reader:
            return "doc.text"
        }
    }


    private func document(for article: Article) -> RSSArticleHTMLDocument {
        var html = article.contentHTML ?? ""
        var loading = false
        var error: String?
        if readerMode == .reader {
            switch store.readerContentState(for: article) {
            case .ready(let body): html = body
            case .loading, .none: loading = true
            case .gone, .failed:
                switch store.articleExtraction {
                case .sourceRules: error = String(localized: "No source rule is assigned or extraction failed.", bundle: .module)
                case .feedContent: error = String(localized: "This feed contains no article text.", bundle: .module)
                default: error = String(localized: "Article extraction failed.", bundle: .module)
                }
            }
        }
        let text = article.bodyParagraphs.joined(separator: "\n\n")
        return RSSArticleHTMLRenderer.render(article: article, source: source, mode: readerMode,
            bodyHTML: html, fallbackText: text.isEmpty ? article.summary : text,
            isLoading: loading, errorMessage: error)
    }
    private func navigationTitle(for article: Article) -> String {
        let title = article.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            return title
        }
        return source?.displayTitle ?? String(localized: "RSS Subscriptions", bundle: .module)
    }
}
struct RSSArticleWebReaderView: UIViewRepresentable {
    let document: RSSArticleHTMLDocument
    let restoreScrollY: Double
    @Binding var findRequestID: UUID?
    let onScrollYChange: (Double) -> Void
    let onOpenLink: (InAppWebURL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.userContentController.addUserScript(WKUserScript(source: Self.installReader, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        configuration.userContentController.add(context.coordinator, contentWorld: .defaultClient, name: "scrollPosition")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.backgroundColor = .clear
        webView.isOpaque = false
        webView.scrollView.backgroundColor = .clear
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { webView.scrollView.topEdgeEffect.style = .soft }
        #endif
        webView.allowsBackForwardNavigationGestures = false
        // Native Safari-style find-in-page (find bar, match count, prev/next,
        // highlighting). Also enables ⌘F with a hardware keyboard.
        webView.isFindInteractionEnabled = true
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self

        if context.coordinator.loadedHTML != document.html {
            context.coordinator.loadedHTML = document.html
            var page = document
            page.html = page.html.replacingOccurrences(of: "data-progress=\"\"", with: "data-progress=\"\(restoreScrollY)\"")
            context.coordinator.load(webView, document: page)
        }

        if let id = findRequestID, context.coordinator.lastFindRequestID != id {
            context.coordinator.lastFindRequestID = id
            webView.findInteraction?.presentFindNavigator(showingReplace: false)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: RSSArticleWebReaderView
        var loadedHTML: String?
        var lastFindRequestID: UUID?

        init(_ parent: RSSArticleWebReaderView) {
            self.parent = parent
        }


        private var allowInitialLoad = false
        func load(_ web: WKWebView, document: RSSArticleHTMLDocument) {
            allowInitialLoad = true
            web.loadHTMLString(document.html, baseURL: document.baseURL)
        }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if allowInitialLoad && action.navigationType == .other && action.targetFrame?.isMainFrame == true {
                allowInitialLoad = false
                decisionHandler(.allow)
                return
            }
            if action.navigationType == .linkActivated, let url = action.request.url,
               let route = InAppWebURL(url) { parent.onOpenLink(route) }
            decisionHandler(.cancel)
        }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "scrollPosition", message.frameInfo.isMainFrame,
                  let value = message.body as? Double, value.isFinite else { return }
            parent.onScrollYChange(value)
        }
    }

    // Only the isolated client world runs code. Feed markup enters an inert
    // template as text, never the main document parser. Build a fresh tree with
    // structural tags and web links only. No inline styles, handlers or forms.
    private static let installReader = """
    (() => {
      const root = document.getElementById('bodyContainer');
      const template = document.createElement('template');
      template.innerHTML = root.textContent;
      const tags = new Set('p strong b em i u del s a img figure figcaption blockquote h1 h2 h3 h4 h5 h6 pre code br hr ul ol li table thead tbody tr th td div span article section sub sup small time details summary'.split(' '));
      const drop = new Set('script style link meta form iframe object embed svg math noframes noscript template'.split(' '));
      function append(input, output, depth) {
        if (depth > 100) return;
        for (const child of input.childNodes) {
          if (child.nodeType === 3) { output.appendChild(document.createTextNode(child.data)); continue; }
          if (child.nodeType !== 1 || drop.has(child.localName)) continue;
          if (!tags.has(child.localName)) { append(child, output, depth + 1); continue; }
          const node = document.createElement(child.localName);
          if (node.localName === 'a' || node.localName === 'img') {
            const attr = node.localName === 'a' ? 'href' : 'src';
            const value = child.getAttribute(attr);
            if (value) try {
              const url = new URL(value, document.baseURI);
              if (url.protocol === 'https:' || (attr === 'href' && url.protocol === 'http:'))
                node.setAttribute(attr, url.href);
            } catch {}
            if (attr === 'src') node.alt = child.getAttribute('alt') || '';
          }
          append(child, node, depth + 1);
          output.appendChild(node);
        }
      }
      root.replaceChildren();
      append(template.content, root, 0);
      const range = () => Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
      const fraction = Number(root.dataset.progress) || 0;
      let active = false;
      const restore = () => { if (!active && fraction > 0) window.scrollTo(0, fraction * range()); };
      restore();
      new ResizeObserver(restore).observe(document.body);
      for (const event of ['touchstart','wheel','keydown']) window.addEventListener(event, () => active = true, {passive:true});
      let timer;
      window.addEventListener('scroll', () => {
        if (!active || range() <= 0) return;
        clearTimeout(timer);
        timer = setTimeout(() => window.webkit.messageHandlers.scrollPosition.postMessage(window.scrollY / range()), 100);
      }, {passive:true});
    })();
    """
}
