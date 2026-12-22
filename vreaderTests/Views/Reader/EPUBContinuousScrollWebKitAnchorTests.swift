// Real WKWebView layout coverage for the existing continuous EPUB generators.
// Synthetic local chapters and a decoded PNG exercise glyph coordinates rather
// than a DOM geometry model. This is not a reader gesture or full-app test.
#if canImport(UIKit)
import Foundation
import Testing
import UIKit
import WebKit
@testable import vreader

@Suite("EPUB continuous-scroll anchor conservation (native WebKit)", .serialized)
@MainActor
struct EPUBContinuousScrollWebKitAnchorTests {
    @Test("Stitched XHTML chapters retain independent text directions and languages in WebKit")
    func mixedChapterDirections() async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: "ltr")
        // Match the mini-rtl fixture, then exercise a body override and an unmarked sibling.
        let documents = [
            #"<html lang="ar" dir="rtl"><body dir="rtl"><p>الفصل الأول</p></body></html>"#,
            #"<html lang="ar" dir="rtl"><body lang="en" dir="ltr"><p>English</p></body></html>"#,
            "<html><body><p>Default</p></body></html>"
        ]
        for (index, xhtml) in documents.enumerated() {
            let chapter = EPUBChapterBodyRewriter.rewrite(
                xhtml: xhtml, spineIndex: index, href: "chapter\(index).xhtml",
                resourceBaseAbsolutePrefix: "file:///book/", linkedStylesheetLoader: { _ in nil })
            try await fixture.execute(EPUBContinuousScrollJS.appendChapterSectionJS(chapter, dividerTitle: nil))
        }
        let result = try await fixture.asyncString("""
        return Array.from(document.querySelectorAll('.vreader-chapter-content p'), p =>
            getComputedStyle(p).direction + ':' + (p.closest('[lang]')?.lang ?? '')
        ).join(',');
        """)
        #expect(result == "rtl:ar,ltr:en,ltr:")
    }

    @Test("prepending preserves the visible text coordinate", arguments: ["ltr", "rtl"], [275, 1375])
    func prependPreservesVisibleText(direction: String, tailHeight: Int) async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: direction)
        let before = try await fixture.prepareChapters(direction: direction, tailHeight: tailHeight)
        let previous = EPUBChapterBody(spineIndex: 1, href: "previous.xhtml",
            bodyHTML: "<div style=\"height:1200px\">Previous source chapter</div>", scopedStyleHTML: "")
        try await fixture.execute(EPUBContinuousScrollJS.prependChapterSectionJS(previous, dividerTitle: nil))
        try await fixture.layoutFrames()
        let after = try await fixture.sample()
        expectStable(before, after, operation: "prepend", direction: direction, tailHeight: tailHeight)
        #expect(after.indices == [1, 2, 3, 4])
    }

    @Test("evicting above preserves text despite scrollTop clamping", arguments: ["ltr", "rtl"], [275, 1375])
    func evictionAbovePreservesVisibleText(direction: String, tailHeight: Int) async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: direction)
        let before = try await fixture.prepareChapters(direction: direction, tailHeight: tailHeight)
        try await fixture.execute(EPUBContinuousScrollJS.removeChapterSectionJS(spineIndex: 2))
        try await fixture.layoutFrames()
        let after = try await fixture.sample()
        expectStable(before, after, operation: "evict-above", direction: direction, tailHeight: tailHeight)
        #expect(after.indices == [3, 4])
    }

    @Test("evicting below does not move the visible source text", arguments: ["ltr", "rtl"])
    func evictionBelowPreservesVisibleText(direction: String) async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: direction)
        let before = try await fixture.prepareChapters(direction: direction, tailHeight: 275)
        try await fixture.execute(EPUBContinuousScrollJS.removeChapterSectionJS(spineIndex: 4))
        try await fixture.layoutFrames()
        let after = try await fixture.sample()
        expectStable(before, after, operation: "evict-below", direction: direction, tailHeight: 275)
        #expect(after.indices == [2, 3])
    }

    @Test("a decoded image growing across the viewport top preserves text", arguments: ["ltr", "rtl"])
    func delayedImagePreservesVisibleText(direction: String) async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: direction)
        let before = try await fixture.prepareChapters(direction: direction, tailHeight: 275, imageAbove: true)
        try #require(before.imageHeight == 0, "SETUP: image must not occupy height before decoding")
        try #require(before.aboveHeight < before.scrollTop, "SETUP: original image section ends above the viewport")

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 384), format: format).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 384))
        }
        let data = try #require(image.pngData())
        let decoded = try await fixture.asyncString("""
        const image = document.getElementById('late-image');
        image.src = 'data:image/png;base64,\(data.base64EncodedString())';
        await image.decode();
        return JSON.stringify({complete: image.complete, width: image.naturalWidth, height: image.naturalHeight});
        """)
        let decodedImage = try JSONDecoder().decode(EPUBAnchorWebKitFixture.DecodedImage.self, from: Data(decoded.utf8))
        try #require(decodedImage.complete && decodedImage.width == 32 && decodedImage.height == 384,
                     "SETUP: the real PNG must decode at its original dimensions")
        try await fixture.layoutFrames()
        let after = try await fixture.sample()
        try #require(after.imageHeight == 384 && after.aboveHeight - before.aboveHeight == 384,
                     "SETUP: decoded image must actually grow the original source section")
        try #require(after.aboveHeight > before.scrollTop,
                     "SETUP: image growth must cross the old viewport top")
        expectStable(before, after, operation: "image-decode", direction: direction, tailHeight: 275)
        #expect(after.indices == before.indices)
    }

    @Test("prepending to the empty document starts at the first line", arguments: ["ltr", "rtl"])
    func emptyRootStartsAtTop(direction: String) async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: direction)
        try await fixture.execute(EPUBContinuousScrollJS.continuousScrollObserverJS)
        try await fixture.layoutFrames()
        let body = EPUBChapterBody(spineIndex: 1, href: "first.xhtml",
            bodyHTML: "<div style=\"height:1975px\"><span id=\"visible-text\">First source line</span></div>", scopedStyleHTML: "")
        try await fixture.execute(EPUBContinuousScrollJS.prependChapterSectionJS(body, dividerTitle: nil))
        try await fixture.layoutFrames()
        let after = try await fixture.sample()
        fixture.record(operation: "empty-prepend", direction: direction, tailHeight: 0, before: nil, after: after)
        #expect(after.scrollTop == 0)
        #expect(after.indices == [1])
        #expect(after.top >= -1 && after.top < after.viewportHeight)
    }

    @Test("a chapter-start seek leaves its heading visible with body padding")
    func chapterStartSeekUsesInnerScrollViewport() async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: "ltr", bodyTopPadding: 86)
        let target = EPUBChapterBody(spineIndex: 1, href: "bravo.xhtml",
            bodyHTML: "<div style=\"height:1600px\"><h1 id=\"visible-text\">Chapter Two</h1></div>",
            scopedStyleHTML: "")
        let following = EPUBChapterBody(spineIndex: 2, href: "charlie.xhtml",
            bodyHTML: "<div style=\"height:1600px\">Following chapter</div>", scopedStyleHTML: "")
        let previous = EPUBChapterBody(spineIndex: 0, href: "alpha.xhtml",
            bodyHTML: "<div style=\"height:1200px\">Previous chapter</div>", scopedStyleHTML: "")
        try await fixture.execute(EPUBContinuousScrollJS.appendChapterSectionJS(target, dividerTitle: "Chapter Two"))
        try await fixture.execute(EPUBContinuousScrollJS.appendChapterSectionJS(following, dividerTitle: nil))
        try await fixture.execute(EPUBContinuousScrollJS.prependChapterSectionJS(previous, dividerTitle: nil))
        try await fixture.layoutFrames()

        try await fixture.execute(EPUBContinuousScrollJS.scrollToSpineFractionJS(spineIndex: 1, fraction: 0))
        try await fixture.layoutFrames()
        let sample = try await fixture.sample()
        let geometry = try await fixture.asyncString("""
        const root = document.getElementById('vreader-scroll-root');
        const section = root.querySelector('[data-vreader-spine-index="1"]');
        return JSON.stringify([
            root.getBoundingClientRect().top + window.scrollY,
            section.getBoundingClientRect().top - root.getBoundingClientRect().top
        ]);
        """)
        let offsets = try JSONDecoder().decode([Double].self, from: Data(geometry.utf8))
        try #require(offsets.count == 2)
        #expect(abs(offsets[0] - 86) <= 1, "Body padding must put the scroll root below the document origin")
        #expect(abs(offsets[1]) <= 1, "The chapter start must align to the inner viewport")
        #expect(sample.indices == [0, 1, 2])
        #expect(sample.text == "Chapter Two")
        #expect(sample.width > 0 && sample.height > 0)
        #expect(sample.top >= 0 && sample.top + sample.height <= sample.viewportHeight / 3)
    }

    @Test("A chapter start lands below the floating bars, and text above it stays behind them")
    func chapterStartClearsTheBars() async throws {
        let fixture = try EPUBAnchorWebKitFixture.attached()
        defer { fixture.close() }
        try await fixture.load(direction: "rtl", bodyTopPadding: 40, insets: .init(top: 100, bottom: 80))
        _ = try await fixture.prepareChapters(direction: "rtl", tailHeight: 1375)
        func geometry(_ spine: Int) async throws -> [Double] {
            try await fixture.execute(EPUBContinuousScrollJS.scrollToSpineFractionJS(spineIndex: spine, fraction: 0))
            try await fixture.layoutFrames()
            let value = try await fixture.asyncString("""
            const root = document.getElementById('vreader-scroll-root');
            const section = root.querySelector('[data-vreader-spine-index="\(spine)"]');
            return JSON.stringify([root.getBoundingClientRect().top, section.getBoundingClientRect().top]);
            """)
            return try JSONDecoder().decode([Double].self, from: Data(value.utf8))
        }
        // The app's theme arrives in its own style tags.
        let shown = try await fixture.asyncString("return document.body.innerText;")
        #expect(!shown.contains("padding"), "No style rule may be shown as text")
        let start = 100 + Double(EPUBContinuousScrollJS.Insets.margin)
        for spine in [2, 3] {
            let measured = try await geometry(spine)
            #expect(abs(measured[0]) <= 1, "The column must reach the top of the window")
            #expect(abs(measured[1] - start) <= 1, "The chapter must start below the bars")
        }
    }

    private func expectStable(_ before: EPUBAnchorWebKitFixture.Sample, _ after: EPUBAnchorWebKitFixture.Sample,
                              operation: String, direction: String, tailHeight: Int) {
        EPUBAnchorWebKitFixture.record(operation: operation, direction: direction, tailHeight: tailHeight,
                                      before: before, after: after)
        #expect(abs(after.top - before.top) <= 1)
        #expect(after.text.utf16.elementsEqual(before.text.utf16))
        #expect(after.width > 0 && after.height > 0)
    }
}

@MainActor
private final class EPUBAnchorWebKitFixture: NSObject, WKNavigationDelegate {
    struct Sample: Codable {
        let top: Double
        let width: Double
        let height: Double
        let text: String
        let scrollTop: Double
        let viewportHeight: Double
        let indices: [Int]
        let aboveHeight: Double
        let imageHeight: Double
    }
    struct DecodedImage: Decodable {
        let complete: Bool
        let width: Int
        let height: Int
    }
    private enum FixtureError: Error { case navigationTimeout, processTerminated, missingJavaScriptString }
    // This serialized suite loads only synthetic, storage-free HTML. Keep a
    // private ephemeral session instead of starting a fresh network process
    // for each case. The WebView, navigation and DOM remain per-case.
    private static let session = WKWebsiteDataStore.nonPersistent()
    private let webView: WKWebView
    private var navigationContinuation: CheckedContinuation<Void, Error>?
    private var navigationTimeout: Task<Void, Never>?

    static func attached() throws -> EPUBAnchorWebKitFixture {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
                                 "SETUP: a native UIKit scene is required")
        let keyWindow = scene.windows.first(where: \.isKeyWindow)
        let window = try #require(keyWindow,
                                  "SETUP: native test host must own a visible window")
        try #require(!window.isHidden && window.rootViewController != nil)
        let fixture = EPUBAnchorWebKitFixture(window: window)
        try #require(fixture.webView.window === window)
        return fixture
    }

    private init(window: UIWindow) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = Self.session
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 600, height: 900), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        // A hosting controller owns its SwiftUI hierarchy. Mount the UIKit
        // fixture above its root view without changing the key scene.
        window.addSubview(webView)
    }

    func close() {
        finishNavigation(.failure(CancellationError()))
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.removeFromSuperview()
    }

    func load(direction: String, bodyTopPadding: Int = 0,
              insets: EPUBContinuousScrollJS.Insets? = nil) async throws {
        try #require(direction == "ltr" || direction == "rtl")
        let html = EPUBContinuousScrollJS.bootstrapDocumentHTML(themeCSS: """
        <style id="vreader-theme">
        html { direction: \(direction); }
        body { padding-top: \(bodyTopPadding)px !important; }
        section, .vreader-chapter-content { margin: 0; padding: 0; border: 0; }
        #visible-text { font: 20px/28px sans-serif; white-space: nowrap; }
        </style>
        """, insets: insets)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            navigationContinuation = continuation
            navigationTimeout = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(12)) } catch { return }
                self?.finishNavigation(.failure(FixtureError.navigationTimeout))
            }
            webView.loadHTMLString(html, baseURL: nil)
        }
        try await layoutFrames()
    }

    func prepareChapters(direction: String, tailHeight: Int, imageAbove: Bool = false) async throws -> Sample {
        let text = direction == "rtl" ? "שלום עולם הַיּוֹצֵא" : "Anchored reader text"
        let image = imageAbove ? "<img id=\"late-image\" style=\"display:block;width:32px;height:auto\">" : ""
        let bodies = [
            EPUBChapterBody(spineIndex: 2, href: "above.xhtml", bodyHTML: "<div style=\"height:1590px\"></div>" + image, scopedStyleHTML: ""),
            EPUBChapterBody(spineIndex: 3, href: "visible.xhtml", bodyHTML: "<div style=\"height:1975px;position:relative\"><span id=\"visible-text\" style=\"position:absolute;top:240px\">\(text)</span></div>", scopedStyleHTML: ""),
            EPUBChapterBody(spineIndex: 4, href: "tail.xhtml", bodyHTML: "<div style=\"height:\(tailHeight)px\"></div>", scopedStyleHTML: "")
        ]
        for body in bodies {
            try await execute(EPUBContinuousScrollJS.appendChapterSectionJS(body, dividerTitle: nil))
        }
        try await execute(EPUBContinuousScrollJS.continuousScrollObserverJS)
        try await layoutFrames()
        try await execute("document.getElementById('vreader-scroll-root').scrollTop = 1750")
        try await layoutFrames()
        let before = try await sample()
        try #require(before.viewportHeight == 900 && abs(before.scrollTop - 1750) <= 1,
                     "SETUP: WebKit must lay out the real scroll container at the fixture dimensions")
        try #require(before.top > 0 && before.top < before.viewportHeight && before.width > 0 && before.height > 0,
                     "SETUP: a real visible glyph range is required before mutation")
        try #require(before.indices == [2, 3, 4])
        return before
    }

    func execute(_ script: String) async throws {
        let _: String = try await withCheckedThrowingContinuation { continuation in
            webView.evaluateJavaScript(script + "; 'completed';") { value, error in
                if let error { continuation.resume(throwing: error) }
                else if let value = value as? String { continuation.resume(returning: value) }
                else { continuation.resume(throwing: FixtureError.missingJavaScriptString) }
            }
        }
    }

    func asyncString(_ script: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { result in
                switch result {
                case .success(let value):
                    if let value = value as? String { continuation.resume(returning: value) }
                    else { continuation.resume(throwing: FixtureError.missingJavaScriptString) }
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
        }
    }

    func layoutFrames() async throws {
        let value = try await asyncString("""
        return await new Promise(resolve => {
            const timer = setTimeout(() => resolve('frame-timeout'), 1500);
            requestAnimationFrame(() => requestAnimationFrame(() => { clearTimeout(timer); resolve('frames'); }));
        });
        """)
        try #require(value == "frames", "SETUP: real WebKit animation frames must execute")
    }

    func sample() async throws -> Sample {
        let value = try await asyncString("""
        const root = document.getElementById('vreader-scroll-root');
        const text = document.getElementById('visible-text');
        const range = document.createRange(); range.selectNodeContents(text);
        const rect = range.getBoundingClientRect();
        const above = document.querySelector('[data-vreader-spine-index="2"]');
        const image = document.getElementById('late-image');
        return JSON.stringify({ top: rect.top - root.getBoundingClientRect().top,
            width: rect.width, height: rect.height, text: range.toString(),
            scrollTop: root.scrollTop, viewportHeight: root.clientHeight,
            indices: Array.from(root.querySelectorAll('[data-vreader-spine-index]')).map(s => Number(s.dataset.vreaderSpineIndex)),
            aboveHeight: above ? above.offsetHeight : 0, imageHeight: image ? image.offsetHeight : 0 });
        """)
        return try JSONDecoder().decode(Sample.self, from: Data(value.utf8))
    }

    static func record(operation: String, direction: String, tailHeight: Int, before: Sample?, after: Sample) {
        struct Record: Encodable {
            let operation: String
            let direction: String
            let tailHeight: Int
            let before: Sample?
            let after: Sample
        }
        if let data = try? JSONEncoder().encode(Record(operation: operation, direction: direction,
                tailHeight: tailHeight, before: before, after: after)), let text = String(data: data, encoding: .utf8) {
            print("VREADER_EPUB_WK_ANCHOR " + text)
        }
    }

    func record(operation: String, direction: String, tailHeight: Int, before: Sample?, after: Sample) {
        Self.record(operation: operation, direction: direction, tailHeight: tailHeight, before: before, after: after)
    }

    private func finishNavigation(_ result: Result<Void, Error>) {
        guard let continuation = navigationContinuation else { return }
        navigationContinuation = nil
        navigationTimeout?.cancel()
        navigationTimeout = nil
        continuation.resume(with: result)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishNavigation(.success(())) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finishNavigation(.failure(error)) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finishNavigation(.failure(error)) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finishNavigation(.failure(FixtureError.processTerminated)) }
}
#endif
