#if canImport(UIKit)
import Testing
import Foundation
@testable import vreader

@Suite("Readr PDF per-page annotation writes")
@MainActor
struct ReadrPDFHighlightWriterTests {
    private let fingerprint = DocumentFingerprint(
        contentSHA256: String(repeating: "a", count: 64), fileByteCount: 100, format: .pdf)

    @Test func eachNativePageKeepsItsOwnCanonicalLocatorAndQuote() async throws {
        let events = try await nativeEvents()
        var locators: [Locator] = []
        let remaining = await ReadrPDFHighlightWriter.save(
            events: events, fingerprint: fingerprint, totalPages: 3
        ) { locator, event, note in
            locators.append(locator)
            #expect(locator.textQuote == event.selectedText)
            #expect(locator.charOffsetUTF16 == nil)
            #expect(locator.charRangeStartUTF16 == nil)
            #expect(locator.charRangeEndUTF16 == nil)
            #expect(note == nil)
            return true
        }
        #expect(remaining.isEmpty)
        #expect(locators.map(\.page) == [0, 1, 2])
        #expect(locators.map(\.totalProgression) == [0, 0.5, 1])
        #expect(locators.allSatisfy { $0.bookFingerprint == fingerprint })
    }

    @Test func retryWritesOnlyUnsavedPagesAndKeepsTheNoteUntilLast() async throws {
        let events = try await nativeEvents()
        // The source page carrying the note is deliberately saved last. A
        // failed earlier page leaves the editable note draft uncommitted.
        let noteOrder = [events[1], events[2], events[0]]
        var savedPages: [Int] = []
        let remaining = await ReadrPDFHighlightWriter.save(
            events: noteOrder, fingerprint: fingerprint, totalPages: 3,
            notePage: 0, note: "Initial draft"
        ) { locator, _, note in
            if locator.page == 2 { return false }
            guard let page = locator.page else { Issue.record("A PDF locator needs its source page"); return false }
            savedPages.append(page)
            #expect(note == nil)
            return true
        }
        #expect(savedPages == [1])
        #expect(remaining.map { page(of: $0) } == [2, 0])
        var savedNotes: [String] = []
        let afterRetry = await ReadrPDFHighlightWriter.save(
            events: remaining, fingerprint: fingerprint, totalPages: 3,
            notePage: 0, note: "Edited retained draft"
        ) { locator, _, note in
            guard let page = locator.page else { Issue.record("A PDF locator needs its source page"); return false }
            savedPages.append(page)
            if let note { savedNotes.append(note) }
            return true
        }
        #expect(afterRetry.isEmpty)
        #expect(savedPages == [1, 2, 0])
        #expect(savedNotes == ["Edited retained draft"])
    }

    @Test func outOfDocumentAnchorCannotReachPersistence() async {
        let invalid = ReaderSelectionEvent(selectedText: "Wrong page",
            anchor: .pdf(page: 3, rects: [CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.1)]),
            sourceRect: .zero)
        var calls = 0
        let remaining = await ReadrPDFHighlightWriter.save(
            events: [invalid], fingerprint: fingerprint, totalPages: 3
        ) { _, _, _ in calls += 1; return true }
        #expect(calls == 0)
        #expect(remaining.count == 1)
    }

    private func nativeEvents() async throws -> [ReaderSelectionEvent] {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["First page", "Second page", "Third page"])
            let view = views.makeView(document: document)
            let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0, 1, 2])
            return try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view)).events
        }
    }

    private func page(of event: ReaderSelectionEvent) -> Int? {
        guard case .pdf(let page, _) = event.anchor else { return nil }
        return page
    }
}
#endif
