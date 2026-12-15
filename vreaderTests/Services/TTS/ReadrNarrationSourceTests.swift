#if canImport(UIKit)
import Foundation
import CryptoKit
import PDFKit
import Testing
@testable import vreader

@Suite("Readr narration exact source domains")
@MainActor
struct ReadrNarrationSourceTests {
    @Test(arguments: [BookFormat.txt, .md])
    func nativeTextPreservesRenderedWhitespaceAndTrueUTF16Start(format: BookFormat) async throws {
        let fingerprint = fingerprint(format)
        let text = "First 🌍.\r\n\r\n  Second שָׁלוֹם.\nThird."
        let offset = (text as NSString).range(of: "Second").location
        let locator = try #require(Locator.validated(bookFingerprint: fingerprint, charOffsetUTF16: offset))
        let provider: any AIDocumentProvider = format == .txt
            ? AITXTDocumentProvider(fingerprint: fingerprint, text: text, currentLocator: locator)
            : AIMarkdownDocumentProvider(fingerprint: fingerprint, renderedText: text, currentLocator: locator)
        let plan = try await ReadrNarrationSourceBuilder.build(provider: provider, title: "Book", toc: [])
        #expect(plan.text == text)
        #expect(plan.fromOffset == offset)
        #expect(plan.context.documentOffsetUTF16 == 0)
        #expect(plan.context.positionNotice == nil)
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: plan.text, fromOffset: plan.fromOffset, context: plan.context)
        #expect(service.documentCursorUTF16 == offset)
    }

    @Test func verifiedLocalTXTRecoversExactPositionAndRejectsChangedBytes() async throws {
        let original = "First 🌍.\nSecond שָׁלוֹם."
        let bytes = Data(original.utf8)
        let fp = DocumentFingerprint(contentSHA256: SHA256.hash(data: bytes)
            .map { String(format: "%02x", $0) }.joined(),
            fileByteCount: Int64(bytes.count), format: .txt)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try bytes.write(to: url)
        let offset = (original as NSString).range(of: "Second").location
        let locator = try #require(Locator.validated(bookFingerprint: fp, charOffsetUTF16: offset))
        let plan = try await ReadrNarrationSourceBuilder.verifiedTXTFile(
            url: url, fingerprint: fp, locator: locator, title: "Book", toc: [])
        #expect(plan.text == original)
        #expect(plan.fromOffset == offset)
        #expect(plan.context.documentOffsetUTF16 == 0)
        try Data(repeating: 65, count: bytes.count).write(to: url)
        await #expect(throws: ReadrNarrationSourceError.documentUnavailable) {
            try await ReadrNarrationSourceBuilder.verifiedTXTFile(
                url: url, fingerprint: fp, locator: locator, title: "Book", toc: [])
        }
    }

    @Test func pdfUsesLiveCurrentPageAndNeverInventsFlatDocumentOffsets() async throws {
        let fingerprint = fingerprint(.pdf)
        let facade = NarrationPDFSourceProbe(pages: ["Ignore earlier.", "Current 🌍.\n", "", "Last page."], current: 1)
        let provider = AIPDFDocumentProvider(fingerprint: fingerprint, facade: facade)
        let plan = try await ReadrNarrationSourceBuilder.build(provider: provider, title: "PDF", toc: [])
        #expect(facade.requestedPages == [1, 2, 3])
        #expect(plan.text == "Current 🌍.\n\n\nLast page.")
        #expect(plan.fromOffset == 0)
        #expect(plan.context.documentOffsetUTF16 == nil)
        #expect(plan.context.navigationSpans.map(\.locator.page) == [1, 3])
        #expect(plan.context.positionNotice == "Reading from the beginning of PDF page 2")
        let cursor = ReadrNarrationCursor(text: plan.text, context: plan.context)
        let last = (plan.text as NSString).range(of: "Last").location
        #expect(cursor.navigationLocator(at: last)?.page == 3)
        #expect(cursor.navigationLocator(at: last)?.textQuote == nil)
        #expect(cursor.documentOffset(local: last) == nil)
    }

    @Test func scannedCurrentPDFPageDoesNotJumpAheadToAnUnrequestedPage() async {
        let facade = NarrationPDFSourceProbe(pages: ["", "Later text."], current: 0)
        let provider = AIPDFDocumentProvider(fingerprint: fingerprint(.pdf), facade: facade)
        await #expect(throws: ReadrNarrationSourceError.noSelectableText) {
            try await ReadrNarrationSourceBuilder.build(provider: provider, title: "Scan", toc: [])
        }
        #expect(facade.requestedPages == [0])
    }

    @Test func missingPDFCurrentPageNeverDefaultsToPageZero() async {
        let facade = NarrationPDFSourceProbe(pages: ["First."], current: nil)
        let provider = AIPDFDocumentProvider(fingerprint: fingerprint(.pdf), facade: facade)
        await #expect(throws: ReadrNarrationSourceError.currentPositionUnavailable) {
            try await ReadrNarrationSourceBuilder.build(provider: provider, title: "PDF", toc: [])
        }
        #expect(facade.requestedPages.isEmpty)
    }

    @Test func readiumStartsAtUniqueNativeQuoteInItsOwnHref() async throws {
        let fingerprint = fingerprint(.epub)
        let currentText = "Earlier. Exact שָׁלוֹם 🌍. Later."
        let current = try #require(Locator.validated(bookFingerprint: fingerprint, href: "chapter2.xhtml",
            progression: 0.99, textQuote: "Exact שָׁלוֹם 🌍."))
        let facade = NarrationReadiumSourceProbe(current: current, resources: [
            .init(href: "chapter1.xhtml", sourceUnitIndex: 0, title: "One", text: "Exact שָׁלוֹם 🌍.",
                locator: .init(bookFingerprint: fingerprint, href: "chapter1.xhtml")),
            .init(href: "chapter2.xhtml", sourceUnitIndex: 1, title: "Two", text: currentText,
                locator: .init(bookFingerprint: fingerprint, href: "chapter2.xhtml"))
        ])
        let provider = AIReadiumDocumentProvider(fingerprint: fingerprint, facade: facade)
        let plan = try await ReadrNarrationSourceBuilder.build(provider: provider, title: "EPUB", toc: [])
        #expect(plan.text == currentText)
        #expect(plan.fromOffset == (currentText as NSString).range(of: "Exact").location)
        #expect(plan.context.positionNotice == nil)
        #expect(plan.context.documentOffsetUTF16 == nil)
        let cursor = ReadrNarrationCursor(text: plan.text, context: plan.context)
        #expect(cursor.navigationLocator(at: plan.fromOffset)?.href == "chapter2.xhtml")
        #expect(cursor.navigationLocator(at: plan.fromOffset)?.textQuote == "Exact שָׁלוֹם 🌍.")
    }

    @Test func repeatedReadiumQuoteRequiresContextOrAnExplicitApproximation() async throws {
        let fingerprint = fingerprint(.epub)
        let text = "One. Repeated. Two. Repeated. Three."
        let locator = try #require(Locator.validated(bookFingerprint: fingerprint, href: "two.xhtml",
            progression: 0.6, textQuote: "Repeated."))
        let facade = NarrationReadiumSourceProbe(current: locator, resources: [
            .init(href: "two.xhtml", sourceUnitIndex: 0, title: "Two", text: text,
                locator: .init(bookFingerprint: fingerprint, href: "two.xhtml"))
        ])
        let provider = AIReadiumDocumentProvider(fingerprint: fingerprint, facade: facade)
        let approximate = try await ReadrNarrationSourceBuilder.build(provider: provider, title: "EPUB", toc: [])
        #expect(approximate.context.positionNotice != nil)
        facade.currentLocator = try #require(Locator.validated(bookFingerprint: fingerprint, href: "two.xhtml",
            progression: 0.1, textQuote: "Repeated.", textContextBefore: "Two. ", textContextAfter: " Three."))
        let exact = try await ReadrNarrationSourceBuilder.build(provider: provider, title: "EPUB", toc: [])
        #expect(exact.fromOffset == (text as NSString).range(of: "Repeated.", options: .backwards).location)
        #expect(exact.context.positionNotice == nil)
    }

    @Test func selectedTextRequiresKnownNativeRangeAndPreservesWhitespace() {
        let info = TextSelectionInfo(selectedText: "  שָׁלוֹם 🌍  ", startUTF16: 70, endUTF16: 84,
            documentStartUTF16: 70)
        let known = ReadrNarrationSourceBuilder.selection(info, format: .txt, bookKey: "book", title: "Book")
        #expect(known.text == info.selectedText)
        #expect(known.context.documentOffsetUTF16 == 70)
        #expect(known.context.isSelection)
        let native = ReadrNarrationSourceBuilder.selection(info, format: .pdf, bookKey: "book", title: "Book")
        #expect(native.context.documentOffsetUTF16 == nil)
        let missing = ReadrNarrationSourceBuilder.selection(
            TextSelectionInfo(selectedText: "Word", startUTF16: NSNotFound, endUTF16: NSNotFound),
            format: .md, bookKey: "book", title: "Book")
        #expect(missing.context.documentOffsetUTF16 == nil)
    }


    @Test func pdfListenFromSelectedOccurrenceContinuesAndRetainsExcerptAction() async throws {
        try await withAsyncPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: [
                "Repeat phrase. Middle. Repeat phrase. Tail words.", "Following page."
            ])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let page = try #require(document.page(at: 0))
            let firstText = try #require(page.string)
            let lastText = try #require(document.page(at: 1)?.string)
            let range = (firstText as NSString).range(of: "Repeat phrase.", options: .backwards)
            try #require(range.location != NSNotFound && range.length > 0
                && range.location < page.numberOfCharacters
                && range.length <= page.numberOfCharacters - range.location)
            let selected = try #require(page.selection(for: range))
            let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selected, in: view))
            let target = try #require(snapshot.narrationTarget(in: connection))
            let fp = fingerprint(.pdf)
            let provider = AIPDFDocumentProvider(fingerprint: fp,
                facade: AIPDFKitDocumentFacade(document: document, pdfView: view))
            let plan = try await ReadrNarrationSourceBuilder.buildPDF(
                provider: provider, from: target, title: "PDF", toc: [])
            #expect(target.range.startUTF16 == range.location)
            #expect(range.location > (firstText as NSString).range(of: "Repeat phrase.").location)
            #expect(plan.fromOffset == range.location)
            #expect(plan.text == firstText + "\n\n" + lastText)
            #expect((plan.text as NSString).substring(from: plan.fromOffset).contains("Tail words."))
            #expect(plan.context.navigationSpans.map(\.locator.page) == [0, 1])
            #expect(plan.context.documentOffsetUTF16 == nil)
            #expect(!plan.context.isSelection)
            #expect(plan.context.positionNotice == nil)

            let excerpt = ReadrNarrationSourceBuilder.selection(
                TextSelectionInfo(selectedText: snapshot.selectedText, startUTF16: NSNotFound, endUTF16: NSNotFound),
                format: .pdf, bookKey: fp.canonicalKey, title: "PDF")
            #expect(excerpt.text == snapshot.selectedText)
            #expect(excerpt.fromOffset == 0)
            #expect(excerpt.context.isSelection)

            let event = try #require(snapshot.events.first)
            let saved = ReadrPDFAnnotationTarget(bookFingerprintKey: fp.canonicalKey,
                pageIndex: 0, anchor: event.anchor, expectedText: event.selectedText)
            let savedTarget = try #require(ReadrPDFAnnotationNavigation.textTarget(
                for: saved, fingerprint: fp.canonicalKey, connection: connection))
            #expect(savedTarget.range.startUTF16 == range.location)
            let missingGeometry = ReadrPDFAnnotationTarget(bookFingerprintKey: fp.canonicalKey,
                pageIndex: 0, anchor: .pdf(page: 0, rects: []), expectedText: event.selectedText)
            #expect(ReadrPDFAnnotationNavigation.textTarget(
                for: missingGeometry, fingerprint: fp.canonicalKey, connection: connection) == nil)

            let staleText = ReadrPDFTextTarget(pageIndex: target.pageIndex, range: target.range,
                expectedText: target.expectedText, pageTextSHA256: String(repeating: "0", count: 64))
            await #expect(throws: ReadrNarrationSourceError.pdfSelectionPositionUnavailable) {
                try await ReadrNarrationSourceBuilder.buildPDF(
                    provider: provider, from: staleText, title: "PDF", toc: [])
            }
            let replacement = try ReadrPDFSelectionFixture.document(texts: [firstText, lastText])
            view.document = replacement
            connection.connect(view)
            #expect(snapshot.narrationTarget(in: connection) == nil)
        }
    }

    @Test(arguments: ["🌍 ", "e\u{301} ", "שָׁלוֹם 👩🏽‍💻 "])
    func pdfListenUsesOriginalCharacterConversionWithoutInventingGlobalOffsets(prefix: String) throws {
        let pageText = prefix + "target tail."
        let range = (pageText as NSString).range(of: "target")
        let target = ReadrPDFTextTarget(pageIndex: 7,
            range: UTF16Range(startUTF16: range.location, endUTF16: NSMaxRange(range)),
            expectedText: "target", pageTextSHA256: ReadrPDFSourceDigest.sha256(pageText))
        #expect(prefix.utf16.count != prefix.count)
        #expect(target.narrationUTF16Offset(in: pageText) == prefix.utf16.count)
        #expect(target.narrationUTF16Offset(in: pageText + "changed") == nil)
        let insideCharacter = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: 1, endUTF16: 2),
            expectedText: "\u{301}", pageTextSHA256: ReadrPDFSourceDigest.sha256("e\u{301}"))
        #expect(insideCharacter.narrationUTF16Offset(in: "e\u{301}") == nil)
    }

    private func fingerprint(_ format: BookFormat) -> DocumentFingerprint {
        DocumentFingerprint(contentSHA256: String(repeating: "b", count: 64), fileByteCount: 50, format: format)
    }
}

@MainActor
private final class NarrationPDFSourceProbe: AIPDFDocumentFacading {
    let pages: [String]
    var currentPageIndex: Int?
    var requestedPages: [Int] = []
    var pageCount: Int { pages.count }
    init(pages: [String], current: Int?) { self.pages = pages; currentPageIndex = current }
    func text(forPage index: Int) async throws -> String { requestedPages.append(index); return pages[index] }
}

@MainActor
private final class NarrationReadiumSourceProbe: AIReadiumPublicationFacading {
    var currentLocator: Locator?
    let sourceResources: [AIReadiumResource]
    init(current: Locator, resources: [AIReadiumResource]) { currentLocator = current; sourceResources = resources }
    func resources() async throws -> [AIReadiumResource] { sourceResources }
}
#endif
