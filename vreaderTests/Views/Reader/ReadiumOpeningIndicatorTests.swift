#if canImport(UIKit)
import Testing
import UIKit
import WebKit
@testable import vreader

@Suite("EPUB opening indicator ends with the first visible page", .serialized) @MainActor
struct ReadiumOpeningIndicatorTests {
    private func makePage(alpha: CGFloat, x: CGFloat) -> (window: UIWindow, root: UIView, page: WKWebView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let root = UIView(frame: window.bounds)
        let page = WKWebView(frame: CGRect(x: x, y: 0, width: 400, height: 800))
        page.scrollView.alpha = alpha
        root.addSubview(page)
        window.addSubview(root)
        return (window, root, page)
    }

    @Test func aTransparentSpreadIsStillLoading() {
        let fixture = makePage(alpha: 0, x: 0)
        #expect(!ReadiumFirstSpread.isVisible(in: fixture.root))
        fixture.page.scrollView.alpha = 1
        #expect(ReadiumFirstSpread.isVisible(in: fixture.root))
    }

    @Test func aPreloadedNeighbourDoesNotCount() {
        let fixture = makePage(alpha: 1, x: 400)
        #expect(!ReadiumFirstSpread.isVisible(in: fixture.root))
    }

    @Test func aFadedContainerDoesNotCount() {
        let fixture = makePage(alpha: 1, x: 0)
        let container = UIView(frame: fixture.root.bounds)
        fixture.root.addSubview(container)
        container.addSubview(fixture.page)
        container.alpha = 0
        #expect(!ReadiumFirstSpread.isVisible(in: fixture.root))
    }

    @Test func waitingEndsWithoutAPage() async {
        await ReadiumFirstSpread.waitUntilVisible(timeout: .milliseconds(120)) { nil }
    }
}
#endif
