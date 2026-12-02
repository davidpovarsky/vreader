#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
@testable import vreader

@Suite("Readr PDF navigation paints the exact native target without replacing selection")
@MainActor
struct ReadrPDFNativeNavigationTests {
    @Test func nativeOutlineExplicitZoomIsAppliedToTheActualView() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["Page one", "Page two"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        view.autoScales = true
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let target = ReadrPDFDestinationTarget(documentIdentity: try #require(connection.documentIdentity),
            pageIndex: 1, point: CGPoint(x: 40, y: 250), zoom: 1.75)
        let navigation = ReadrPDFNativeNavigation()
        #expect(navigation.navigate(to: target, connection: connection))
        #expect(view.currentPage === document.page(at: 1))
        #expect(abs(view.scaleFactor - 1.75) < 0.001)
        #expect(!view.autoScales)
        #expect(view.document === document)
        navigation.clear()
    }

    @Test func repeatedSamePageSearchPaintsOnlyTheRequestedOccurrence() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["needle first needle second"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
        let page = try #require(document.page(at: 0))
        let original = try #require(page.selection(for: (source.text as NSString).range(of: "first")))
        view.setCurrentSelection(original, animate: false)
        let selected = view.currentSelection
        let range = (source.text as NSString).range(of: "needle", options: .backwards)
        let navigation = ReadrPDFNativeNavigation()
        #expect(navigation.navigate(to: try #require(source.target(for: range)), connection: connection))
        let paint = try #require(view.highlightedSelections?.first)
        #expect(paint.range(at: 0, on: page) == range)
        #expect(view.currentSelection === selected)
        navigation.clear()
        #expect(view.highlightedSelections?.isEmpty != false)
        #expect(view.currentSelection === selected)
    }

    @Test func continuousFitWidthSearchKeepsActualSourcePageAndPaint() throws {
        let filler = Array(repeating: "A line of original PDF text.", count: 16).joined(separator: "\n")
        let document = try ReadrPDFSelectionFixture.document(texts: [
            "Previous page", filler + "\nunique-target", "Following page"
        ])
        let view = ReadrPDFSelectionFixture.view(document: document)
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.layoutIfNeeded()
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let source = try #require(ReadrPDFPageSource.capture(pageIndex: 1, connection: connection))
        let page = try #require(document.page(at: 1))
        let range = (source.text as NSString).range(of: "unique-target")
        #expect(range.location != NSNotFound)
        let navigation = ReadrPDFNativeNavigation()
        #expect(navigation.navigate(to: try #require(source.target(for: range)), connection: connection))
        let paint = try #require(view.highlightedSelections?.first)
        #expect(view.currentPage === page)
        #expect(view.bounds.intersects(view.convert(paint.bounds(for: page), from: page)))
        #expect(paint.range(at: 0, on: page) == range)
        #expect(view.autoScales)
        navigation.clear()
    }
    @Test func ambiguousLegacyQuoteCannotGuessTheFirstOccurrenceOrAnotherPage() {
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "needle", in: "needle first needle second") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "needle", in: "other page") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "", in: "text") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "café", in: "cafe\u{301}") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "needle", in: "a needle") == NSRange(location: 2, length: 6))
    }

    @Test func overlappingLiteralMatchesRemainAmbiguousUnlessContextSelectsOne() {
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaa") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaa", before: "a")
            == NSRange(location: 1, length: 2))
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaa", after: "a")
            == NSRange(location: 0, length: 2))
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaaa", before: "a", after: "a")
            == NSRange(location: 1, length: 2))
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "😀😀", in: "😀😀😀") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "😀😀", in: "😀😀😀", before: "😀")
            == NSRange(location: 2, length: 4))
    }

    @Test func nativeOutlineZeroZoomKeepsCurrentScaleAndRejectsAReplacementDocument() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["Page one", "Page two"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        view.autoScales = false
        view.scaleFactor = 1.5
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let target = ReadrPDFDestinationTarget(documentIdentity: try #require(connection.documentIdentity),
            pageIndex: 1, point: CGPoint(x: 40, y: 250), zoom: 0)
        let navigation = ReadrPDFNativeNavigation()
        #expect(navigation.navigate(to: target, connection: connection))
        #expect(view.currentPage === document.page(at: 1))
        #expect(abs(view.scaleFactor - 1.5) < 0.001)
        view.document = try ReadrPDFSelectionFixture.document(texts: ["Replacement"])
        connection.connect(view)
        #expect(!navigation.navigate(to: target, connection: connection))
        navigation.clear()
    }
}
#endif
