import Foundation
import NookKit
@testable import NookReaderUI
import SwiftUI
import Testing
import UIKit
import WebKit

/// NetNewsWire is hidden until its original interface is mounted. A device that
/// had chosen it must open Yuedu and keep the choice for later.
@Suite("Article interface choice")
@MainActor
struct ArticleInterfaceTests {
    @Test func pickerOffersYueduAndNook() {
        #expect(ArticleInterface.available == [.yuedu, .nook])
    }

    @Test func storedNetNewsWireOpensYueduAndStaysStored() throws {
        let suite = "ArticleInterfaceTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("netNewsWire", forKey: ArticleInterface.storageKey)

        let stored = AppStorage(wrappedValue: ArticleInterface.nook, ArticleInterface.storageKey, store: defaults)
        #expect(stored.wrappedValue == .netNewsWire)
        #expect(stored.wrappedValue.presented == .yuedu)
        #expect(defaults.string(forKey: ArticleInterface.storageKey) == "netNewsWire")
    }

    @Test func offeredChoicesOpenThemselves() {
        for choice in ArticleInterface.available {
            #expect(ArticleInterface(rawValue: choice.rawValue) == choice)
            #expect(choice.presented == choice)
        }
    }
}

/// The subscriptions page is pushed by the host, which hands it a closure. A page that is
/// drawn again for each new closure updates its toolbar, which makes the stack build the
/// page again: over 100 times a second, with the main thread never idle.
@Suite("Article subscriptions page")
@MainActor
struct ArticleSubscriptionsPageTests {
    private struct Host: View {
        let onDraw: () -> Void

        var body: some View {
            NavigationStack {
                Text(verbatim: "Sources").navigationDestination(isPresented: .constant(true)) {
                    // The page asks for its rows' destinations each time it is drawn.
                    RSSListView { page in
                        onDraw()
                        return page
                    }
                }
            }
        }
    }

    @Test func pushedPageComesToRest() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        var draws = 0
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Host { draws += 1 })
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // Unfixed, the page kept the main thread to itself: this sleep returned after 222
        // seconds and 78,084 draws. So the count from the start is what tells.
        try await Task.sleep(for: .seconds(3))
        #expect(draws > 0, "The page must have been drawn")
        #expect(draws < 500, "The page is drawn without end: \(draws) times")
    }
}

/// The article's text runs behind the top bar, but it must start below it.
@Suite("Article start position")
@MainActor
struct ArticleStartPositionTests {
    private struct Host: View {
        let document: RSSArticleHTMLDocument

        var body: some View {
            NavigationStack {
                RSSArticleWebReaderView(document: document, restoreScrollY: 0, findRequestID: .constant(nil),
                                        onScrollYChange: { _ in }, onOpenLink: { _ in })
                    .ignoresSafeArea(.container, edges: .vertical)
                    .navigationTitle(Text(verbatim: "Article"))
                    .toolbarTitleDisplayMode(.inline)
            }
        }
    }

    private func document(_ paragraphs: Int) -> RSSArticleHTMLDocument {
        let article = Article(id: "a", feedID: "f", title: "Article", summary: "", bodyParagraphs: [],
                              publishedAt: .distantPast, url: URL(string: "https://example.com/a")!,
                              estimatedReadMinutes: 1, isRead: true, isStarred: false)
        let body = (1...paragraphs).map { "<p>Paragraph \($0) of a long article.</p>" }.joined()
        return RSSArticleHTMLRenderer.render(article: article, source: nil, mode: .reader, bodyHTML: body,
                                             fallbackText: "", isLoading: false, errorMessage: nil)
    }

    private func webView(in view: UIView) -> WKWebView? {
        (view as? WKWebView) ?? view.subviews.lazy.compactMap { webView(in: $0) }.first
    }

    @Test func articleStartsBelowTheBarOnEachLoad() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let host = UIHostingController(rootView: Host(document: document(60)))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // The second load is the full text replacing the feed's summary.
        for paragraphs in [60, 90] {
            host.rootView = Host(document: document(paragraphs))
            var web: WKWebView?
            var text = ""
            for _ in 0..<150 where !text.contains("Paragraph \(paragraphs) ") {
                try await Task.sleep(for: .milliseconds(200))
                web = webView(in: window)
                text = (try? await web?.evaluateJavaScript("document.body.innerText")) as? String ?? ""
            }
            try #require(text.contains("Paragraph \(paragraphs) "), "The article must have loaded")
            try await Task.sleep(for: .milliseconds(500))
            let page = try #require(web)
            let bar = page.safeAreaInsets.top
            #expect(bar > 40, "The text must run behind the bar")
            let position = try #require(try await page.evaluateJavaScript(
                "document.querySelector('.headerContainer').getBoundingClientRect().top + window.scrollY") as? Double)
            let start = position - page.scrollView.contentOffset.y
            #expect(start >= bar && start < bar + 20, "The article starts at \(start), the bar ends at \(bar)")
        }
    }
}

/// The page's header names the feed at the side reading starts from, with its letter at the far side.
@Suite(.serialized) @MainActor
struct ArticleHeaderDirectionTests {
    @Test(arguments: [("שיעור חדש", "פסקה ראשונה בעברית.", true), ("A new lesson", "A first paragraph.", false)])
    func feedNameLeadsInReadingDirection(title: String, text: String, startsAtRight: Bool) async throws {
        let article = Article(id: "a", feedID: "f", title: title, summary: "", bodyParagraphs: [],
                              publishedAt: .distantPast, url: URL(string: "https://example.com/a")!,
                              estimatedReadMinutes: 1, isRead: true, isStarred: false)
        let document = RSSArticleHTMLRenderer.render(article: article, source: nil, mode: .reader, bodyHTML: "<p>\(text)</p>",
                                                     fallbackText: "", isLoading: false, errorMessage: nil)
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        web.loadHTMLString(document.html.replacing("dir=\"auto\"", with: startsAtRight ? "dir=\"rtl\"" : "dir=\"ltr\""), baseURL: nil)
        let script = """
        (() => { const n = document.querySelector('.feedlink'), t = document.querySelector('.headerTable');
        if (!n || document.readyState !== 'complete') return null;
        const a = n.getBoundingClientRect(), b = t.getBoundingClientRect(); return [a.left - b.left, b.right - a.right]; })()
        """
        var gaps: [Double]?
        for _ in 0..<100 where gaps == nil {
            gaps = try? await web.evaluateJavaScript(script) as? [Double]
            if gaps == nil { try await Task.sleep(for: .milliseconds(100)) }
        }
        let found = try #require(gaps)
        #expect(found[startsAtRight ? 1 : 0] < 8, "\(found)")
        #expect(found[startsAtRight ? 0 : 1] > 58, "\(found)")
    }
}
