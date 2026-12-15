#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
@testable import vreader

@Suite("Readr PDF reflow annotations keep native geometry and source tokens")
@MainActor
struct ReadrPDFReflowAnnotationTests {
    @Test func reflowSelectionBecomesTheExactNativeSecondOccurrenceUnderItsProducerToken() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["needle first needle second"])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            let range = (source.text as NSString).range(of: "needle", options: .backwards)
            let info = TextSelectionInfo(selectedText: "needle", startUTF16: range.location, endUTF16: NSMaxRange(range))
            let snapshot = try #require(ReadrPDFReflowSelection.capture(info, source: source, connection: connection))
            #expect(snapshot.nativeSelection.range(at: 0, on: try #require(document.page(at: 0))) == range)
            let producer = UUID()
            var cache = ReadrPDFSelectionCache()
            let storedToken = cache.store(snapshot, token: producer)
            #expect(storedToken == producer)
            let consumed = cache.consume(token: producer, document: document)
            #expect(consumed?.selectedText == "needle")
            #expect(ReadrPDFReflowSelection.capture(TextSelectionInfo(selectedText: "other",
                startUTF16: range.location, endUTF16: NSMaxRange(range)), source: source, connection: connection) == nil)
        }
    }

    @Test func repeatedQuotePaintUsesSavedPDFGeometryAndPreservesTheHighlightID() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["needle first needle second"])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            let range = (source.text as NSString).range(of: "needle", options: .backwards)
            let target = try #require(source.target(for: range))
            let selection = try #require(ReadrPDFNavigationResolver.selection(for: target, in: connection))
            let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
            let event = try #require(snapshot.events.first)
            let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "7", count: 64), fileByteCount: 100, format: .pdf)
            let locator = try #require(LocatorFactory.pdf(fingerprint: fingerprint, page: 0, textQuote: "needle"))
            let record = HighlightRecord(highlightId: UUID(), locator: locator, anchor: event.anchor,
                profileKey: "saved", selectedText: "needle", color: "green", note: "Exact note",
                createdAt: .distantPast, updatedAt: .distantPast)
            let projection = ReadrPDFReflowHighlights.project([record], source: source, connection: connection)
            #expect(projection.unmappedCount == 0)
            #expect(projection.painted.map(\.range) == [range])
            #expect(projection.lookup.map(\.id) == [record.highlightId])
            #expect(projection.lookup.first?.hasNote == true)
        }
    }
}
#endif
