// Purpose: Feature #56 WI-10 — pin the R-EPUB-CFI fix in
// `EPUBHighlightBridge.selectionTrackingJS` / `highlightAPIJS`.
// Bilingual mode injects `<div data-vreader-decoration>` siblings
// after each translatable block; without skipping them, the XPath
// `getXPath` serializer would count them in `parent.childNodes`,
// shifting every sibling index and breaking persisted highlight
// anchoring (Feature #11).
//
// This is the regression-source pin gating WI-10's merge. The plan's
// `EPUBHighlightAnchoringRegressionTests (extend Feature #11 coverage)`
// row says this test must prove the `getXPath` decoration-skip works.
// We pin the JS source pattern — the runtime XPath behavior is
// verified at slice verification time by the `vreader-debug://`
// harness over a fixture book with both highlights and bilingual on.
//
// @coordinates-with: EPUBHighlightJS.swift, EPUBBilingualJS.swift,
//   dev-docs/plans/20260519-feature-56-bilingual-reading.md (R-EPUB-CFI)

#if canImport(UIKit)
import Foundation
import Testing
import WebKit
@testable import vreader

@Suite("Feature #56 WI-10 — EPUB highlight anchoring regression (R-EPUB-CFI)")
struct EPUBHighlightAnchoringRegressionTests {

    @Test("selection tracking JS skips data-vreader-decoration siblings")
    func selectionTrackingJSSkipsDecorationSiblings() {
        // The fix lives in `getXPath` inside `selectionTrackingJS`:
        // every `parent.childNodes` traversal must skip nodes
        // carrying `data-vreader-decoration`. Without this, the
        // XPath sibling index counts bilingual translation blocks,
        // shifting persisted-highlight anchoring under bilingual on.
        let js = EPUBHighlightBridge.selectionTrackingJS
        #expect(
            js.contains("data-vreader-decoration"),
            "selectionTrackingJS must reference `data-vreader-decoration` so its XPath sibling-index traversal skips bilingual translation blocks. Otherwise turning bilingual on shifts every persisted highlight by N siblings."
        )
    }

    @Test("XPath resolver matches paths via document.evaluate (no manual sibling walk)")
    func highlightAPIJSUsesDocumentEvaluate() {
        // The decoration-skip lives ONLY in the producer
        // (`selectionTrackingJS.getXPath`). The resolver
        // (`highlightAPIJS.resolveNodeFromXPath`) delegates path
        // matching to `document.evaluate`, so it does NOT need its
        // own decoration filter — the XPath engine matches the path
        // the producer serialized verbatim.
        //
        // What this test pins is the resolver staying delegated:
        // a regression that replaced `document.evaluate` with a
        // manual sibling-index walk on the resolver side would
        // re-introduce the decoration-shift bug, since that walk
        // would need its OWN decoration filter to stay in sync.
        // Keeping the resolver index-walk-free is the contract.
        let js = EPUBHighlightBridge.highlightAPIJS
        #expect(
            js.contains("document.evaluate"),
            "highlightAPIJS must resolve XPath via `document.evaluate` (not a manual sibling-index walk). The engine matches the path the producer (selectionTrackingJS) serialized; the producer's decoration-skip is then sufficient for R-EPUB-CFI. A manual resolver walk would need its own decoration filter and re-introduce the two-place-update fragility we just removed."
        )
    }

    @Test("selectionTrackingJS preserves the text() axis token after the fix")
    func selectionTrackingJSPreservesTextAxis() {
        // R-EPUB-CFI's decoration-skip MUST NOT corrupt the text-node
        // path serializer. The pre-fix code emits `/text()[N]` for
        // text-node boundaries; the fix only adds a filter on the
        // element sibling counter — text-node handling is untouched.
        // Pin the `/text()` token survives.
        let js = EPUBHighlightBridge.selectionTrackingJS
        #expect(
            js.contains("text()"),
            "selectionTrackingJS must still emit `/text()[N]` after the R-EPUB-CFI decoration-skip; the skip applies only to element siblings, not to text-node serialization."
        )
    }
}

/// Continuous scrolling, the default: a highlight must show, change colour and go away while the
/// book stays open. Everything went to a slot the scrolling page never reads.
@Suite("EPUB highlights in a continuously scrolling book")
@MainActor
struct EPUBStitchedHighlightTests {
    private static let page = """
    <!DOCTYPE html><html><head></head><body>
    <section data-vreader-spine-index="0" data-vreader-href="one.xhtml"><div class="vreader-chapter-content"><p>first chapter words</p></div></section>
    <section data-vreader-spine-index="1" data-vreader-href="two.xhtml"><div class="vreader-chapter-content"><p>second chapter words</p></div></section>
    </body></html>
    """

    private func record(_ id: UUID, color: String) -> HighlightRecord {
        let fingerprint = DocumentFingerprint(
            contentSHA256: String(repeating: "a", count: 64), fileByteCount: 1, format: .epub)
        let path = "/html/body/p/text()"
        return HighlightRecord(
            highlightId: id,
            locator: Locator(bookFingerprint: fingerprint, href: "two.xhtml", progression: 0,
                             totalProgression: 0, cfi: "", page: nil, charOffsetUTF16: nil,
                             charRangeStartUTF16: nil, charRangeEndUTF16: nil, textQuote: "second",
                             textContextBefore: nil, textContextAfter: nil),
            anchor: .epub(href: "two.xhtml", cfi: "", serializedRange: EPUBSerializedRange(
                startContainerPath: path, startOffset: 0, endContainerPath: path, endOffset: 6)),
            profileKey: "test", selectedText: "second", color: color, note: nil,
            createdAt: .now, updatedAt: .now)
    }

    @Test func showsRecoloursAndDisappearsWithoutReopening() async throws {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        web.loadHTMLString(Self.page, baseURL: nil)
        for _ in 0..<200 {
            if try await web.evaluateJavaScript("document.querySelectorAll('section').length") as? Int == 2 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        _ = try await web.evaluateJavaScript(EPUBHighlightBridge.highlightAPIJS + "; true")
        let handle = EPUBWebViewEvaluatorHandle()
        handle.webView = web
        let renderer = EPUBHighlightRenderer()
        var lost: [String] = []
        renderer.onInjectJS = { lost.append($0) }
        renderer.stitchedPage = .init(chapterHrefs: ["one.xhtml", "two.xhtml"], evaluate: { handle.send($0) })

        let id = UUID()
        let painted = "(window.__vreader_highlightRanges['\(id.uuidString)'] || '').toString()"
        let style = "(document.getElementById('vreader-hl-style-\(id.uuidString)') || {textContent: ''}).textContent"

        renderer.apply(record: record(id, color: "yellow"))
        #expect(try await web.evaluateJavaScript(painted) as? String == "second", "Painted in its own chapter")
        let yellow = try await web.evaluateJavaScript(style) as? String
        #expect(yellow?.contains("255, 235, 59") == true)

        renderer.restore(records: [record(id, color: "blue")], forHref: "one.xhtml", using: nil)
        let blue = try await web.evaluateJavaScript(style) as? String
        #expect(blue?.contains("66, 133, 244") == true, "A new colour replaces the old one")

        renderer.remove(id: id)
        #expect(try await web.evaluateJavaScript(painted) as? String == "")
        #expect(lost.isEmpty)
    }

    private final class Messages: NSObject, WKScriptMessageHandler {
        var last: Any?
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            last = message.body
        }
    }

    /// The reader's own page with these chapters loaded.
    private func reader(chapters: [Int]) async throws -> (WKWebView, Messages) {
        let messages = Messages()
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(messages, name: "selectionChanged")
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 400), configuration: configuration)
        web.loadHTMLString(
            "<!DOCTYPE html><html><head></head><body><div id=\"\(EPUBContinuousScrollJS.scrollRootID)\"></div></body></html>",
            baseURL: nil)
        for _ in 0..<200 {
            let ready = try await web.evaluateJavaScript(
                "document.getElementById('\(EPUBContinuousScrollJS.scrollRootID)') != null")
            if ready as? Bool == true { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        for index in chapters {
            let body = EPUBChapterBody(spineIndex: index, href: "\(index).xhtml",
                                       bodyHTML: "<p>opening \(index)</p><p>words \(index)</p>", scopedStyleHTML: "")
            _ = try await web.evaluateJavaScript(
                EPUBContinuousScrollJS.appendChapterSectionJS(body, dividerTitle: "Chapter \(index)") + "; true")
        }
        _ = try await web.evaluateJavaScript(
            EPUBHighlightBridge.highlightAPIJS + ";" + EPUBHighlightBridge.selectionTrackingJS + "; true")
        return (web, messages)
    }

    /// Selects real text, then paints it where other chapters are loaded. The place used to be
    /// counted from the whole page, so it held only while the same chapters were loaded.
    @Test func aSelectedPlaceBelongsToItsChapterAndNotToTheLoadedPage() async throws {
        let (web, messages) = try await reader(chapters: [0, 1])
        _ = try await web.evaluateJavaScript("""
        window.getSelection().selectAllChildren(
            document.querySelector('[data-vreader-spine-index="1"] .vreader-chapter-content').children[1]); true
        """)
        for _ in 0..<100 where messages.last == nil { try await Task.sleep(for: .milliseconds(50)) }
        let message = try #require(messages.last)
        let selected = try #require(EPUBHighlightBridge.parseSelectionMessage(message))
        #expect(selected.sectionHref == "1.xhtml")
        #expect(selected.range.startContainerPath.hasPrefix("/html/body/p[2]"))

        // What older versions saved for the same words.
        let path = "/html/body/div/section[2]/div[2]/p[2]/text()[1]"
        let old = EPUBSerializedRange(
            startContainerPath: path, startOffset: 0, endContainerPath: path, endOffset: 7)
        let (elsewhere, _) = try await reader(chapters: [1, 2])
        for page in [web, elsewhere] {
            for range in [selected.range, old] {
                let id = UUID().uuidString
                _ = try await page.evaluateJavaScript(EPUBHighlightBridge.restoreHighlightsInSectionJS(
                    spineIndex: 1, highlights: [(id: id, range: range, color: "yellow", quote: "words 1",
                                                 contextBefore: nil, contextAfter: nil)]) + "; true")
                let painted = try await page.evaluateJavaScript(
                    "(window.__vreader_highlightRanges['\(id)'] || '').toString()") as? String
                #expect(painted == "words 1", "\(range.startContainerPath)")
            }
        }
    }

    @Test func clearingEndsTheSelectionInThePage() async throws {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        web.loadHTMLString(Self.page, baseURL: nil)
        for _ in 0..<200 {
            if try await web.evaluateJavaScript("document.querySelectorAll('section').length") as? Int == 2 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        _ = try await web.evaluateJavaScript("window.getSelection().selectAllChildren(document.querySelector('p')); true")
        #expect(try await web.evaluateJavaScript("window.getSelection().toString()") as? String == "first chapter words")
        let handle = EPUBWebViewEvaluatorHandle()
        handle.webView = web
        handle.clearTextSelection()
        #expect(try await web.evaluateJavaScript("window.getSelection().toString()") as? String == "")
    }
}
#endif
