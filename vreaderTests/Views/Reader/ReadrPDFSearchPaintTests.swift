#if canImport(UIKit)
import Testing
import PDFKit
@testable import vreader

@Suite("Readr PDF temporary search paint preserves native selection")
@MainActor
struct ReadrPDFSearchPaintTests {
    @Test func paintingAndClearingNeverReplaceTheUsersSelection() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Search match", "User selected text"])
            let view = views.makeView(document: document)
            let userSelection = try ReadrPDFSelectionFixture.selection(in: document, pages: [1])
            let match = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
            view.setCurrentSelection(userSelection, animate: false)
            let nativeSelection = try #require(view.currentSelection)
            let paint = try #require(ReadrPDFSearchPaint.show(match, in: view))

            #expect(view.currentSelection === nativeSelection)
            #expect(view.currentSelection?.string == userSelection.string)
            #expect(view.currentSelection?.pages == userSelection.pages)
            #expect(view.highlightedSelections?.count == 1)
            ReadrPDFSearchPaint.clear(paint, from: view)
            #expect(view.highlightedSelections?.isEmpty != false)
            #expect(view.currentSelection === nativeSelection)
            #expect(view.currentSelection?.string == userSelection.string)
        }
    }

    @Test func anOlderClearCannotRemoveNewerPaintOrPaintAnotherDocument() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["First hit", "Second hit"])
            let view = views.makeView(document: document)
            let first = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
            let second = try ReadrPDFSelectionFixture.selection(in: document, pages: [1])
            let oldPaint = try #require(ReadrPDFSearchPaint.show(first, in: view))
            let newPaint = try #require(ReadrPDFSearchPaint.show(second, in: view))
            ReadrPDFSearchPaint.clear(oldPaint, from: view)
            #expect(view.highlightedSelections?.count == 1)
            #expect(view.highlightedSelections?.first === newPaint)

            view.document = try ReadrPDFSelectionFixture.document(texts: ["Different source"])
            #expect(ReadrPDFSearchPaint.show(first, in: view) == nil)
        }
    }
}
#endif
