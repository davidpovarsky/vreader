#if canImport(UIKit)
import PDFKit
import Testing
import UIKit
@testable import vreader

@MainActor
@Suite("Cold live PDF capture", .serialized)
struct ReadrPDFPreparationTests {
    @Test func coldCaptureSuspendsWhilePageIsIncompleteAndCancellationCannotPublish() async throws {
        let fixture = try ReadrPDFTestColumns(mode: "words")
        let page = try #require(fixture.document.page(at: 0))
        var turns = 0
        var pulse: Task<Void, Never>?
        var slices = 0
        let start = ContinuousClock.now
        var firstPulse: Duration?
        let task = Task { @MainActor in
            try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true }, didSlice: { count in
                #expect(count <= 64)
                slices += 1
                if pulse == nil {
                    pulse = Task { @MainActor in
                        firstPulse = start.duration(to: .now)
                        turns += 1
                    }
                }
            })
        }
        let model = try await task.value
        #expect(slices > 1)
        #expect(turns == 1)
        let delay = try #require(firstPulse)
        #expect(delay < start.duration(to: .now))
        #expect(model.text.contains("ומקור דברי רבינו"))
        var repeatedSlices = 0
        _ = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true }, didSlice: { _ in repeatedSlices += 1 })
        #expect(repeatedSlices == 0)

        let second = try ReadrPDFTestColumns(mode: "visual")
        let other = try #require(second.document.page(at: 0))
        var cancelledAt = 0
        let cancelled = Task { @MainActor in
            try await ReadrPDFPageGeometry.prepare(other, isCurrent: { true }, didSlice: { _ in
                cancelledAt += 1
                withUnsafeCurrentTask { $0?.cancel() }
            })
        }
        do {
            _ = try await cancelled.value
            Issue.record("Cancelled PDFKit capture published a model")
        } catch is CancellationError {
            #expect(cancelledAt == 1)
            #expect(ReadrPDFPageGeometry.cached(other) == nil)
        }
        withExtendedLifetime((fixture, second)) {}
    }

    @Test func indexedMultiwordResultsNeverCrossSections() async throws {
        let fp = DocumentFingerprint(contentSHA256: String(repeating: "c", count: 64),
            fileByteCount: 500, format: .pdf)
        let service = SearchService(store: try SearchIndexStore())
        try await service.indexBook(fingerprint: fp,
            textUnits: [TextUnit(sourceUnitId: "pdf:page:0", text: "אב גד\u{2029}הו זח גד הו")],
            segmentBaseOffsets: nil)
        let hits = try await service.search(query: "גד הו", bookFingerprint: fp, page: 0, pageSize: 20)
        #expect(hits.results.count == 1)
        #expect(hits.results.first?.pdfTextTarget?.range.startUTF16 == 12)
    }
}
#endif

#if canImport(UIKit)
extension ReadrPDFPreparationTests {
    @Test func latestRequestOwnsColdNavigationAndPreparedDrag() async throws {
        try await withAsyncPDFKitTestViews { views in
            let fixture = try ReadrPDFTestColumns(mode: "words")
            let view = views.makeView(document: fixture.document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let requests = ReadrPDFPreparation()
            var results = [Int]()
            requests.run(index: 0, connection: connection) { _ in results.append(1) }
            requests.run(index: 0, connection: connection) { page in
                #expect(ReadrPDFPageGeometry.cached(page) != nil)
                results.append(2)
            }
            await requests.waitForCompletion()
            #expect(results == [2])
            let page = try #require(fixture.document.page(at: 0))
            let snapshot = try await ReadrPDFSelectionSnapshot.prepared(from: CGPoint(x: 427, y: 555),
                to: CGPoint(x: 427, y: 523), previous: nil, tolerance: 10, on: page, in: view)
            #expect(snapshot?.selectedText.contains(ReadrPDFTestColumns.right[4]) == true)
        }
    }
}
#endif

#if canImport(UIKit)
extension ReadrPDFPreparationTests {
    @Test func live691PageScanAllowsInterveningMainActorWork() async throws {
        // A real PDFKit text layer with deterministic page count and query.
        let pages = (0..<691).map { "שלום עולם דברי \($0)" }
        let document = try ReadrPDFSelectionFixture.document(texts: pages)
        var started = false
        var pulse = false
        var interleaved = false
        let results = try await ReadrPDFNativeFind.matches(document: document, query: "דברי", mode: .normalized) {
            if !started {
                started = true
                Task { @MainActor in pulse = true }
            } else if pulse {
                interleaved = true
            }
            return true
        }
        #expect(interleaved)
        #expect(results.map(\.pageIndex) == Array(0..<691))
    }
}
#endif

#if canImport(UIKit)
extension ReadrPDFPreparationTests {
    @Test func projectionRetainsPreparedGeometryOutsideTheCache() async throws {
        try await withAsyncPDFKitTestViews { views in
            let fixture = try ReadrPDFTestColumns(mode: "words")
            let view = views.makeView(document: fixture.document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let page = try #require(fixture.document.page(at: 0))
            let model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true })
            // A second page object has no cache entry. Pin its model only
            // for capture, exactly as for an oversized preparation result.
            let bytes = try #require(fixture.document.dataRepresentation())
            let other = try #require(PDFDocument(data: bytes))
            let uncached = try #require(other.page(at: 0))
            let otherView = views.makeView(document: other)
            let second = ReadrPDFViewConnection()
            second.connect(otherView)
            defer { second.disconnect(otherView) }
            let source = try #require(ReadrPDFPageGeometry.withModel(model, on: uncached) {
                ReadrPDFPageSource.capture(pageIndex: 0, connection: second)
            })
            #expect(ReadrPDFPageGeometry.cached(uncached) == nil)
            #expect(source.preparedModel(for: uncached)?.text == model.text)
            #expect(source.preparedModel(for: page) == nil)
            #expect(source.estimatedBytes >= model.estimatedBytes)
            #expect(source.livePage(in: second) === uncached)
            #expect(source.glyphBounds(offsetUTF16: 0, connection: second) != nil)
            #expect(ReadrPDFPageGeometry.cached(uncached) == nil)
        }
    }
}
#endif
