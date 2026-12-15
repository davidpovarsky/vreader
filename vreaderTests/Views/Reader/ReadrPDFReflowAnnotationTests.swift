#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
import UIKit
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
            let selection = try #require(ReadrPDFReflowSelection.capture(info, source: source, connection: connection))
            let snapshot = try #require(selection.snapshot)
            #expect(selection.request(token: UUID(), readerToken: nil).allowsSourceAnchoredActions)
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

    @Test func hebrewReflowCopyKeepsExactTextWithoutNativeGeometry() async throws {
        try await withPDFKitTestViews { views in
            let font = try #require(UIFont(name: "ArialHebrew", size: 18))
            let document = try ReadrPDFSelectionFixture.document(texts: [
                "הַיּוֹצֵא מן הכלל 123\nשָׁלוֹם עוֹלָם, טוּר שֵׁנִי",
                "עמוד נפרד"
            ], font: font)
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            let multiline = source.text.contains(where: \.isNewline)
            try #require(multiline)
            try #require(source.text.unicodeScalars.contains { (0x05B0...0x05BC).contains($0.value) })
            let info = TextSelectionInfo(selectedText: source.text, startUTF16: 0, endUTF16: source.lengthUTF16)
            let pending = ReadrPDFReflowSelection.capture(
                info, source: source, connection: connection, resolveNative: { _, _ in nil }
            )
            let capture = try #require(pending)
            #expect(capture.snapshot == nil)
            let token = UUID()
            let readerToken = UUID()
            let payload = capture.request(token: token, readerToken: readerToken)
            #expect(payload.requestToken == token && payload.readerToken == readerToken)
            #expect(payload.selection.startUTF16 == NSNotFound && payload.selection.endUTF16 == NSNotFound)

            var copied: String?
            let center = NotificationCenter()
            #expect(SelectionPopoverActionRouter.route(
                action: .copy, payload: payload, notificationCenter: center, copyText: { copied = $0 }
            ) == .completed)
            let copiedText = try #require(copied)
            #expect(copiedText.utf16.elementsEqual(source.text.utf16))
            let anchoredActions: [SelectionPopoverAction] = [.note, .highlight(.yellow), .readFromHere]
            for action in anchoredActions {
                #expect(SelectionPopoverActionRouter.route(
                    action: action, payload: payload, notificationCenter: center
                ) == .deferredNotYetWired(action))
            }
            var cache = ReadrPDFSelectionCache()
            _ = cache.store(capture.snapshot, token: token)
            #expect(cache.token == token)
            #expect(cache.consume(token: token, document: document) == nil)

            let stale = ReadrPDFPageSource(documentIdentity: source.documentIdentity,
                pageIndex: source.pageIndex, text: source.text + " שונה")
            #expect(ReadrPDFReflowSelection.capture(
                info, source: stale, connection: connection, resolveNative: { _, _ in nil }
            ) == nil)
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
