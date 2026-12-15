#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
@testable import vreader

@Suite("Readr PDF reading view maps only the actual page source")
@MainActor
struct ReadrPDFReadingSourceTests {
    @Test func pageSourceRetainsBlankPagesAndExactSecondOccurrenceWithoutFlattening() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["", "needle first. needle second."])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let blank = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            #expect(!blank.hasReadableText)
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 1, connection: connection))
            let range = (source.text as NSString).range(of: "needle", options: .backwards)
            let target = try #require(source.target(for: range))
            let selection = try #require(ReadrPDFNavigationResolver.selection(for: target, in: connection))
            let page = try #require(document.page(at: 1))
            #expect(selection.range(at: 0, on: page) == range)
            #expect(target.pageIndex == 1)
            #expect(source.target(for: NSRange(location: 0, length: 0)) == nil)
            #expect(source.target(for: NSRange(location: Int.max, length: 1)) == nil)
            #expect(view.document === document)
        }
    }

    @Test func nativePointNeedsAnActualGlyphIntersectionAndMatchingPageSource() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Visible character proof."])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let page = try #require(document.page(at: 0))
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            let bounds = page.characterBounds(at: 0)
            #expect(bounds.width > 0 && bounds.height > 0)
            let point = CGPoint(x: bounds.midX, y: bounds.midY)
            #expect(source.offset(at: point, connection: connection) == 0)
            #expect(source.offset(at: CGPoint(x: -1000, y: -1000), connection: connection) == nil)
            view.document = try ReadrPDFSelectionFixture.document(texts: ["Other document."])
            connection.connect(view)
            #expect(source.offset(at: point, connection: connection) == nil)
        }
    }

    @Test func localResumeIsSubordinateToCanonicalPageDigestAndExactUTF16Bounds() throws {
        let defaults = try #require(UserDefaults(suiteName: "ReadrPDFResume-\(UUID())"))
        let store = ReadrPDFSourceResumeStore(defaults: defaults)
        let fingerprint = "pdf-source-test-\(UUID())"
        let source = ReadrPDFPageSource(documentIdentity: UUID(), pageIndex: 4, text: "cafe\u{301} 😀")
        let length = (source.text as NSString).length
        store.save(fingerprint: fingerprint, source: source, offsetUTF16: length)
        #expect(store.offset(fingerprint: fingerprint, canonicalPage: 4, source: source) == length)
        #expect(store.offset(fingerprint: fingerprint, canonicalPage: 3, source: source) == nil)
        let changed = ReadrPDFPageSource(documentIdentity: UUID(), pageIndex: 4, text: "café 😀")
        #expect(store.offset(fingerprint: fingerprint, canonicalPage: 4, source: changed) == nil)
        store.save(fingerprint: fingerprint, source: source, offsetUTF16: Int.max)
        #expect(store.offset(fingerprint: fingerprint, canonicalPage: 4, source: source) == length)
        store.remove(fingerprint: fingerprint)
        #expect(store.offset(fingerprint: fingerprint, canonicalPage: 4, source: source) == nil)
    }

    @Test func nativeViewportRetainsTheSameViewDocumentAndZoomAcrossReadingView() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Page one", "Page two"])
            let view = views.makeView(document: document)
            view.autoScales = false
            view.scaleFactor = 1.5
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let viewport = try #require(ReadrPDFNativeViewport.capture(connection: connection))
            view.go(to: try #require(document.page(at: 1)))
            view.scaleFactor = 0.8
            #expect(viewport.restore(connection: connection))
            #expect(connection.pdfView === view)
            #expect(view.document === document)
            #expect(abs(view.scaleFactor - 1.5) < 0.001)
            view.document = try ReadrPDFSelectionFixture.document(texts: ["Replacement"])
            connection.connect(view)
            #expect(!viewport.restore(connection: connection))
        }
    }
}
#endif
