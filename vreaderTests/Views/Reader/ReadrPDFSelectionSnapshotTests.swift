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

#if canImport(UIKit)
extension ReadrPDFSelectionSnapshotTests {
    @Test func unrepresentableSelectedPageKeepsNativeTextButCannotWriteAPartialAnnotation() async throws {
        let document = try makeZeroWidthSecondPageSelectionDocument()
        let firstPage = try #require(document.page(at: 0))
        let secondPage = try #require(document.page(at: 1))
        try #require(document.pageCount == 2 && !document.isLocked && document.allowsCopying)
        try #require(firstPage.numberOfCharacters > 0 && secondPage.numberOfCharacters > 0,
                     "SETUP: PDFKit must expose both text objects before this fixture can exercise capture.")
        let first = try #require(firstPage.selection(for: NSRange(location: 0, length: firstPage.numberOfCharacters)))
        let second = try #require(secondPage.selection(for: NSRange(location: 0, length: secondPage.numberOfCharacters)))
        let firstText = try #require(first.string)
        let secondText = try #require(second.string)
        try #require(!firstText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     && !secondText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                     "SETUP: the second page must contain actual selected native text, not a blank page.")

        let selection = PDFSelection(document: document)
        selection.add(first)
        selection.add(second)
        let nativeText = try #require(selection.string)
        try #require(selection.pages.count == 2
                     && selection.pages.contains(firstPage) && selection.pages.contains(secondPage))
        try #require(nativeText.contains(firstText) && nativeText.contains(secondText))
        try #require(selection.numberOfTextRanges(on: firstPage) > 0
                     && selection.numberOfTextRanges(on: secondPage) > 0)
        let lines = selection.selectionsByLine()
        let usableRects: (PDFPage) -> [CGRect] = { page in
            lines.filter { $0.pages.contains(page) }.map { $0.bounds(for: page) }.filter { rect in
                rect.origin.x.isFinite && rect.origin.y.isFinite
                    && rect.width.isFinite && rect.height.isFinite
                    && rect.width > 0 && rect.height > 0
            }
        }
        try #require(!usableRects(firstPage).isEmpty && usableRects(secondPage).isEmpty,
                     "SETUP: zero horizontal text scale must actually produce unusable second-page geometry in PDFKit.")

        let view = ReadrPDFSelectionFixture.view(document: document)
        let firstOnly = try #require(ReadrPDFSelectionSnapshot.capture(selection: first, in: view))
        try #require(firstOnly.events.count == 1,
                     "SETUP: the first page must be independently annotatable, so partial capture is observable.")
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
        #expect(snapshot.selectedText == nativeText)
        #expect(snapshot.nativeSelection.string == nativeText)
        #expect(snapshot.nativeSelection.pages.count == 2)
        #expect(snapshot.events.isEmpty)

        // Use the existing writer boundary; this is not database durability evidence.
        let fingerprint = DocumentFingerprint(
            contentSHA256: String(repeating: "a", count: 64), fileByteCount: 100, format: .pdf)
        var writes = 0
        let remaining = await ReadrPDFHighlightWriter.save(
            events: snapshot.events, fingerprint: fingerprint, totalPages: document.pageCount,
            notePage: 0, note: "Do not save only the first page"
        ) { _, _, _ in
            writes += 1
            return true
        }
        #expect(writes == 0)
        #expect(remaining.isEmpty)
    }

    @Test func representableEnglishAndHebrewPagesKeepTheirPacketAcrossAnEmptyPage() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts: [
            "English selection stays on its source page.",
            "",
            "שלום עולם והיוצא מן הכלל",
            "This source page is intentionally outside the selection."
        ])
        let view = ReadrPDFSelectionFixture.view(document: document)
        // Reverse insertion still uses document order for canonical page events.
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [2, 0])
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
        #expect(snapshot.selectedText == selection.string)
        #expect(snapshot.nativeSelection.string == selection.string)
        #expect(snapshot.events.count == 2)
        let pages = snapshot.events.compactMap { event -> Int? in
            guard case .pdf(let page, _) = event.anchor else { return nil }
            return page
        }
        #expect(pages == [0, 2])
        for event in snapshot.events {
            guard case .pdf(let pageIndex, let rects) = event.anchor else {
                Issue.record("Both selected source pages must retain their PDF anchors")
                continue
            }
            let expected = try ReadrPDFSelectionFixture.selection(in: document, pages: [pageIndex])
            let expectedText = try #require(expected.string)
            try #require(!expectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(event.selectedText == expectedText)
            #expect(!rects.isEmpty)
        }

        let fingerprint = DocumentFingerprint(
            contentSHA256: String(repeating: "a", count: 64), fileByteCount: 100, format: .pdf)
        var savedPages: [Int] = []
        let remaining = await ReadrPDFHighlightWriter.save(
            events: snapshot.events, fingerprint: fingerprint, totalPages: document.pageCount
        ) { locator, event, _ in
            if let page = locator.page { savedPages.append(page) }
            #expect(locator.textQuote == event.selectedText)
            #expect(locator.bookFingerprint == fingerprint)
            #expect(locator.charOffsetUTF16 == nil)
            return true
        }
        #expect(savedPages == [0, 2])
        #expect(remaining.isEmpty)
    }

    /// A valid tiny PDF with a nonempty second text object and zero horizontal
    /// glyph scale. Every platform-dependent property is required by the test.
    private func makeZeroWidthSecondPageSelectionDocument() throws -> PDFDocument {
        let firstStream = "BT\n/F1 14 Tf\n1 0 0 1 40 720 Tm\n(First selected source page) Tj\nET\n"
        let secondStream = "BT\n/F1 14 Tf\n0 Tz\n1 0 0 1 40 720 Tm\n(Second selected source page) Tj\nET\n"
        let objects = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 800] /Resources << /Font << /F1 5 0 R >> >> /Contents 6 0 R >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 800] /Resources << /Font << /F1 5 0 R >> >> /Contents 7 0 R >>",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
            "<< /Length \(firstStream.utf8.count) >>\nstream\n\(firstStream)endstream",
            "<< /Length \(secondStream.utf8.count) >>\nstream\n\(secondStream)endstream"
        ]
        var data = Data("%PDF-1.4\n".utf8)
        var offsets: [Int] = []
        for (index, object) in objects.enumerated() {
            offsets.append(data.count)
            data.append(Data("\(index + 1) 0 obj\n\(object)\nendobj\n".utf8))
        }
        let xref = data.count
        data.append(Data("xref\n0 \(objects.count + 1)\n0000000000 65535 f \n".utf8))
        for offset in offsets {
            let digits = String(offset)
            try #require(digits.count <= 10)
            data.append(Data((String(repeating: "0", count: 10 - digits.count) + digits + " 00000 n \n").utf8))
        }
        data.append(Data("trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n".utf8))
        return try #require(PDFDocument(data: data))
    }
}
#endif
