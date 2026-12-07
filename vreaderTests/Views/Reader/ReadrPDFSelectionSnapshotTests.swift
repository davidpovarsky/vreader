#if canImport(UIKit)
import Testing
import PDFKit
import UIKit
@testable import vreader

@Suite("Readr PDF selection — real page geometry and token ownership")
@MainActor
struct ReadrPDFSelectionSnapshotTests {
    @Test func capturesExactTextAndKeepsEveryPageSeparate() throws {
        let document = try makeDocument()
        let view = ReadrPDFSelectionFixture.view(document: document)
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0, 1])
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))

        #expect(snapshot.selectedText == selection.string)
        #expect(snapshot.nativeSelection !== selection)
        #expect(snapshot.events.count == 2)
        for (index, event) in snapshot.events.enumerated() {
            guard case .pdf(let pageIndex, let rects) = event.anchor else {
                Issue.record("PDF selections must keep PDF anchors")
                continue
            }
            #expect(pageIndex == index)
            let page = try #require(document.page(at: index))
            let expected = try ReadrPDFSelectionFixture.selection(in: document, pages: [index])
            #expect(event.selectedText == expected.string)
            let lineRects = selection.selectionsByLine()
                .filter { $0.pages.contains(page) }
                .map { $0.bounds(for: page) }
                .filter { !$0.isEmpty }
            #expect(rects == PDFAnnotationBridge.normalizeRects(lineRects, pageBounds: page.bounds(for: .mediaBox)))
            #expect(!rects.isEmpty)
        }
    }

    @Test func singlePageHebrewSelectionKeepsNativeTextAndLineGeometry() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: [
            "היוצא מן הכלל והיוצא מזה\nשהיוצא מן הספר הַיּוֹצֵא לעמוד\nשלום עולם והיוצא מן הכלל"
        ])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
        #expect(snapshot.selectedText == selection.string)
        #expect(snapshot.events.count == 1)
        #expect(snapshot.events.first?.selectedText == selection.string)
        let page = try #require(document.page(at: 0))
        guard case .pdf(let index, let rects) = snapshot.events[0].anchor else {
            Issue.record("Hebrew selection must keep its PDF page anchor")
            return
        }
        #expect(index == 0)
        let nativeRects = selection.selectionsByLine().map { $0.bounds(for: page) }.filter { !$0.isEmpty }
        #expect(!rects.isEmpty)
        #expect(rects == PDFAnnotationBridge.normalizeRects(nativeRects, pageBounds: page.bounds(for: .mediaBox)))
    }

    @Test func frozenSelectionDoesNotFollowLaterNativeRangeMutation() throws {
        let document = try makeDocument()
        let view = ReadrPDFSelectionFixture.view(document: document)
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
        let originalText = selection.string
        selection.add(try ReadrPDFSelectionFixture.selection(in: document, pages: [1]))

        #expect(selection.pages.count == 2)
        #expect(snapshot.nativeSelection.pages.count == 1)
        #expect(snapshot.selectedText == originalText)
        #expect(snapshot.nativeSelection.string == originalText)
        #expect(snapshot.events.count == 1)
    }

    @Test func geometryRestoresOnlyOnThePagesActuallySelected() throws {
        let document = try makeDocument()
        let view = ReadrPDFSelectionFixture.view(document: document)
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0, 1])
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
        for event in snapshot.events {
            guard case .pdf(let index, let rects) = event.anchor else { continue }
            let page = try #require(document.page(at: index))
            let restored = PDFAnnotationBridge.createHighlightFromAnchor(event.anchor, color: "green", in: document)
            #expect(restored.count == rects.count)
            #expect(restored.map(\.bounds) == PDFAnnotationBridge.denormalizeRects(
                rects, pageBounds: page.bounds(for: .mediaBox)))
        }
        #expect(document.page(at: 2)?.annotations.isEmpty == true)
        #expect(document.page(at: 0)?.annotations.isEmpty == false)
        #expect(document.page(at: 1)?.annotations.isEmpty == false)
    }

    @Test func foreignDocumentAndImageOnlySelectionsAreRejected() throws {
        let document = try makeDocument()
        let foreign = try makeDocument()
        let view = ReadrPDFSelectionFixture.view(document: foreign)
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
        #expect(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view) == nil)

        let imageOnly = try ReadrPDFSelectionFixture.document(texts: [""])
        view.document = imageOnly
        #expect(ReadrPDFSelectionSnapshot.capture(
            selection: PDFSelection(document: imageOnly), in: view) == nil)
    }

    @Test func latestTokenIsConsumedOnceAndCannotCrossDocuments() throws {
        let document = try makeDocument()
        let view = ReadrPDFSelectionFixture.view(document: document)
        let firstSelection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
        let secondSelection = try ReadrPDFSelectionFixture.selection(in: document, pages: [1])
        let first = try #require(ReadrPDFSelectionSnapshot.capture(selection: firstSelection, in: view))
        let second = try #require(ReadrPDFSelectionSnapshot.capture(selection: secondSelection, in: view))
        var cache = ReadrPDFSelectionCache()
        let oldToken = cache.store(first)
        let currentToken = cache.store(second)
        #expect(cache.consume(token: oldToken, document: document) == nil)
        #expect(cache.consume(token: nil, document: document) == nil)
        #expect(cache.consume(token: currentToken, document: document)?.selectedText == second.selectedText)
        #expect(cache.consume(token: currentToken, document: document) == nil)

        let token = cache.store(first)
        let otherDocument = try makeDocument()
        #expect(cache.consume(token: token, document: otherDocument) == nil)
        #expect(cache.token == nil)
    }

    @Test func noteAndHighlightOwnTheirSnapshotAfterMenuDismisses() throws {
        let document = try makeDocument()
        let view = ReadrPDFSelectionFixture.view(document: document)
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
        var cache = ReadrPDFSelectionCache()
        for action in [SelectionPopoverAction.note, .highlight(.yellow)] {
            let token = cache.store(snapshot)
            cache.didDispatch(action, token: token)
            #expect(cache.consume(token: token, document: document)?.selectedText == snapshot.selectedText)
            #expect(cache.consume(token: token, document: document) == nil)
        }
        let old = cache.store(snapshot)
        let current = cache.store(snapshot)
        cache.didDispatch(.copy, token: old)
        #expect(cache.token == current)
        cache.didDispatch(.copy, token: current)
        #expect(cache.token == nil)
    }

    @Test func clearReleasesTheCapturedNativeSelection() throws {
        let document = try makeDocument()
        let view = ReadrPDFSelectionFixture.view(document: document)
        var cache = ReadrPDFSelectionCache()
        weak var capturedSelection: PDFSelection?
        try autoreleasepool {
            let original = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
            let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: original, in: view))
            capturedSelection = snapshot.nativeSelection
            _ = cache.store(snapshot)
        }
        #expect(capturedSelection != nil)
        cache.clear()
        #expect(capturedSelection == nil)
    }

    private func makeDocument() throws -> PDFDocument {
        try ReadrPDFSelectionFixture.document(texts: [
            "First source page\nSecond line with café and cafe\u{0301}.",
            "Second source page\nSeparate geometry on a different media size.",
            "This page is outside the selection."
        ])
    }
}
#endif
