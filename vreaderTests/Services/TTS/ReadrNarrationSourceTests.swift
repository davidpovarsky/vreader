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


#if canImport(UIKit)
extension ReadrNarrationSourceTests {
    @Test func foliateUsesRegisteredSectionIndexWithoutRewritingCanonicalTOCHref() async throws {
        let fp = fingerprint(.azw3)
        let currentText = "  שָׁלוֹם e\u{301} 🌍.\r\nSecond sentence.\n"
        let current = try #require(Locator.validated(bookFingerprint: fp,
            href: "OPS/chapter-two.xhtml#heading", progression: 0.83, totalProgression: 0.83,
            cfi: "epubcfi(/6/8!/4/2:10)", textQuote: "Second sentence."))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 7, href: current.href, title: "Current section",
            text: currentText, locator: current, mappingPrecision: .approximate))
        let extractor = NarrationFoliateSectionProbe(
            units: ["0", "7", "3", "11"],
            texts: ["0": "Earlier book text.", "7": "Do not extract the cached current section again.",
                    "3": "  Next שָׁלוֹם.\r\n", "11": "Last 👩🏽‍💻 section."])
        let sections = FoliateChapterTextProvider(extractor: extractor)

        // This is the real parent locator shape. A TOC href is not the
        // numeric unit ID consumed by the existing section provider.
        let directUnit = await sections.unit(containing: current)
        #expect(directUnit == nil)
        let before = try await document.snapshot()
        let plan = try await ReadrNarrationSourceBuilder.foliateSource(
            provider: document, sections: sections, current: current,
            bookKey: fp.canonicalKey, title: "Book")
        let expected = currentText + "\n\n  Next שָׁלוֹם.\r\n\n\nLast 👩🏽‍💻 section."
        #expect(Array(plan.text.utf8) == Array(expected.utf8))
        #expect(Array(plan.text.utf16) == Array(expected.utf16))
        #expect(extractor.requestedUnits == ["3", "11"])
        #expect(plan.fromOffset == 0)
        #expect(plan.context.bookKey == fp.canonicalKey)
        #expect(plan.context.positionNotice == "Reading from the beginning of this section")
        #expect(plan.context.documentOffsetUTF16 == nil)
        #expect(plan.context.navigationSpans.isEmpty)
        #expect(plan.context.initialLocator == nil)
        #expect(!plan.context.isSelection)
        let after = try await document.snapshot()
        #expect(after.currentLocator == before.currentLocator)
        #expect(after.currentSourceUnitID == before.currentSourceUnitID)
        #expect(after.currentSectionChunks.map(\.sourceUnitID) == before.currentSectionChunks.map(\.sourceUnitID))
        #expect(after.currentSectionChunks.map { Array($0.text.utf8) }
            == before.currentSectionChunks.map { Array($0.text.utf8) })
    }

    @Test(arguments: [0.0, 0.99])
    func foliateWholeBookProgressNeverBecomesSectionTextOffset(fraction: Double) async throws {
        let fp = fingerprint(.azw3)
        let text = "First in section. Target שָׁלוֹם. Last in section."
        let current = try #require(Locator.validated(bookFingerprint: fp,
            href: "filepos12345", progression: fraction, totalProgression: fraction,
            cfi: "epubcfi(/6/4!/4/2:20)", textQuote: "Target שָׁלוֹם."))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 2, href: current.href, title: nil,
            text: text, locator: current, mappingPrecision: .approximate))
        let extractor = NarrationFoliateSectionProbe(units: ["0", "2"], texts: [:])
        let plan = try await ReadrNarrationSourceBuilder.foliateSource(
            provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
            current: current, bookKey: fp.canonicalKey, title: "Book")
        #expect(Array(plan.text.utf16) == Array(text.utf16))
        #expect(plan.fromOffset == 0)
        #expect(plan.context.documentOffsetUTF16 == nil)
        #expect(plan.context.navigationSpans.isEmpty)
        #expect(plan.context.initialLocator == nil)
        #expect(plan.context.positionNotice == "Reading from the beginning of this section")
        #expect(extractor.requestedUnits.isEmpty)
    }

    @Test(arguments: ["wrongBook", "wrongFormat"])
    func foliateRejectsForeignOrUnsupportedSourceBeforeUnitAccess(kind: String) async throws {
        let fp = fingerprint(kind == "wrongFormat" ? .epub : .azw3)
        let selectedFP = kind == "wrongBook"
            ? DocumentFingerprint(contentSHA256: String(repeating: "c", count: 64),
                fileByteCount: 50, format: .azw3)
            : fp
        let current = try #require(Locator.validated(bookFingerprint: selectedFP,
            href: "OPS/current.xhtml", progression: 0.4))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: "Current text.", locator: current, mappingPrecision: .approximate))
        let extractor = NarrationFoliateSectionProbe(units: ["4"], texts: [:])
        await #expect(throws: ReadrNarrationSourceError.currentPositionUnavailable) {
            try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
                current: current, bookKey: fp.canonicalKey, title: "Book")
        }
        #expect(extractor.listRequests == 0)
        #expect(extractor.requestedUnits.isEmpty)
    }

    @Test(arguments: ["unresolved", "stale", "negative", "missingUnit"])
    func foliateRejectsUnresolvedOrStaleRegisteredSectionWithoutGuessing(kind: String) async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp,
            href: "OPS/current.xhtml#heading", progression: 0.6,
            cfi: "epubcfi(/6/8!/4/2:10)"))
        let prior = try #require(Locator.validated(bookFingerprint: fp,
            href: current.href, progression: 0.2, cfi: "epubcfi(/6/8!/4/2:0)"))
        let section: AILegacyDocumentSection? = kind == "unresolved" ? nil : .init(
            sectionIndex: kind == "negative" ? -1 : 4, href: current.href, title: nil,
            text: "Current text.", locator: kind == "stale" ? prior : current,
            mappingPrecision: .approximate)
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: section)
        let extractor = NarrationFoliateSectionProbe(
            units: kind == "missingUnit" ? ["0", "5"] : ["0", "4", "5"],
            texts: ["0": "Earlier.", "5": "Later."])
        await #expect(throws: ReadrNarrationSourceError.currentPositionUnavailable) {
            try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
                current: current, bookKey: fp.canonicalKey, title: "Book")
        }
        #expect(extractor.listRequests == (kind == "missingUnit" ? 1 : 0))
        #expect(extractor.requestedUnits.isEmpty)
    }

    @Test(arguments: ["", " \t\r\n"])
    func foliateEmptyCurrentSectionDoesNotJumpToLaterText(text: String) async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp, href: "filepos400"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: text, locator: current, mappingPrecision: .approximate))
        let extractor = NarrationFoliateSectionProbe(units: ["4", "5"], texts: ["5": "Later."])
        await #expect(throws: ReadrNarrationSourceError.noRemainingText) {
            try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
                current: current, bookKey: fp.canonicalKey, title: "Book")
        }
        #expect(extractor.listRequests == 0)
        #expect(extractor.requestedUnits.isEmpty)
    }

    @Test(arguments: ["", " \t\r\n"])
    func foliateAmbiguousEmptyLaterSectionNeverReturnsAPartialRemainder(text: String) async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp, href: "filepos400"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: "Current 🌍.", locator: current, mappingPrecision: .approximate))
        let extractor = NarrationFoliateSectionProbe(
            units: ["4", "5", "6"], texts: ["5": text, "6": "Do not skip to this later text."])
        await #expect(throws: ReadrNarrationSourceError.documentUnavailable) {
            try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
                current: current, bookKey: fp.canonicalKey, title: "Book")
        }
        // The production extractor also returns "" for a legitimate empty
        // or image-only section. This conservative refusal covers both.
        #expect(extractor.requestedUnits == ["5"])
    }

    @Test(arguments: ["before", "afterList", "afterText"])
    func foliateCancellationStopsBeforeAnyFurtherExtraction(stage: String) async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp, href: "filepos400"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: "Current text.", locator: current, mappingPrecision: .approximate))
        let extractor = NarrationFoliateSectionProbe(
            units: ["4", "5", "6"], texts: ["5": "Next text.", "6": "Last text."])
        extractor.cancelWhenListing = stage == "afterList"
        extractor.cancelWhenReading = stage == "afterText" ? "5" : nil
        let sections = FoliateChapterTextProvider(extractor: extractor)
        let work = Task { @MainActor in
            if stage == "before" {
                withUnsafeCurrentTask { $0?.cancel() }
            }
            return try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: sections, current: current,
                bookKey: fp.canonicalKey, title: "Book")
        }
        await #expect(throws: CancellationError.self) { try await work.value }
        #expect(extractor.listRequests == (stage == "before" ? 0 : 1))
        #expect(extractor.requestedUnits == (stage == "afterText" ? ["5"] : []))
    }
}

@MainActor
private final class NarrationFoliateSectionProbe: FoliateSectionExtracting {
    let unitValues: [String]
    let texts: [String: String]
    var listRequests = 0
    var requestedUnits: [String] = []
    var cancelWhenListing = false
    var cancelWhenReading: String?

    init(units: [String], texts: [String: String]) {
        unitValues = units
        self.texts = texts
    }

    func extractSections() async -> [TranslationUnitID] {
        listRequests += 1
        if cancelWhenListing { withUnsafeCurrentTask { $0?.cancel() } }
        return unitValues.map { TranslationUnitID(kind: .foliateHref, value: $0) }
    }

    func extractSectionText(_ unit: TranslationUnitID) async -> String {
        requestedUnits.append(unit.value)
        if cancelWhenReading == unit.value { withUnsafeCurrentTask { $0?.cancel() } }
        return texts[unit.value] ?? ""
    }
}
#endif


#if canImport(UIKit)
extension ReadrNarrationSourceTests {
    @Test func foliateDiscardsPreparedTextWhenTheCurrentSectionChanges() async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp, href: "chapter.xhtml",
            progression: 0.4, cfi: "epubcfi(/6/8!/4/2:10)"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: "Current", locator: current, mappingPrecision: .approximate))
        let extractor = NarrationCheckedFoliateSectionProbe(
            units: ["4", "5"], outcomes: ["5": .extracted("Next")])
        extractor.onCheck = { document.updateCurrentSection(nil) }
        do {
            _ = try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
                current: current, bookKey: fp.canonicalKey, title: "Book")
            Issue.record("Returned a plan from a stale Foliate section")
        } catch ReadrNarrationSourceError.currentPositionUnavailable {
            #expect(extractor.checkedUnits == ["5"])
        }
    }

    @Test(arguments: ["leading", "middle", "trailing", "allLater"])
    func foliateCheckedEmptyLaterUnitsPreserveExactRemainder(position: String) async throws {
        let fp = fingerprint(.azw3)
        let currentText = "  שָׁלוֹם e\u{301} 🌍.\r\nCurrent section. "
        let nextText = "  Next 👩🏽‍💻.\r\n"
        let lastText = "Last שָׁלוֹם e\u{301}. "
        let current = try #require(Locator.validated(bookFingerprint: fp,
            href: "OPS/current.xhtml#heading", progression: 0.63,
            cfi: "epubcfi(/6/8!/4/2:10)"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: currentText, locator: current, mappingPrecision: .approximate))
        let outcomes: [String: FoliateSectionTextResult]
        let expected: String
        switch position {
        case "leading":
            outcomes = ["9": .extracted(""), "2": .extracted(nextText), "11": .extracted(lastText)]
            expected = currentText + "\n\n" + nextText + "\n\n" + lastText
        case "middle":
            outcomes = ["9": .extracted(nextText), "2": .extracted(""), "11": .extracted(lastText)]
            expected = currentText + "\n\n" + nextText + "\n\n" + lastText
        case "trailing":
            outcomes = ["9": .extracted(nextText), "2": .extracted(lastText), "11": .extracted("")]
            expected = currentText + "\n\n" + nextText + "\n\n" + lastText
        default:
            outcomes = ["9": .extracted(""), "2": .extracted(""), "11": .extracted("")]
            expected = currentText
        }
        let extractor = NarrationCheckedFoliateSectionProbe(
            units: ["0", "4", "9", "2", "11"], outcomes: outcomes)
        let before = try await document.snapshot()
        let plan = try await ReadrNarrationSourceBuilder.foliateSource(
            provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
            current: current, bookKey: fp.canonicalKey, title: "Book")

        #expect(Array(plan.text.utf8) == Array(expected.utf8))
        #expect(Array(plan.text.utf16) == Array(expected.utf16))
        #expect(extractor.checkedUnits == ["9", "2", "11"])
        #expect(extractor.legacyUnits.isEmpty)
        #expect(plan.fromOffset == 0)
        #expect(plan.context.bookKey == fp.canonicalKey)
        #expect(plan.context.positionNotice == "Reading from the beginning of this section")
        #expect(plan.context.documentOffsetUTF16 == nil)
        #expect(plan.context.navigationSpans.isEmpty)
        #expect(plan.context.initialLocator == nil)
        let after = try await document.snapshot()
        #expect(after.currentLocator == before.currentLocator)
        #expect(after.currentSourceUnitID == before.currentSourceUnitID)
        #expect(after.currentSectionChunks.map { Array($0.text.utf16) }
            == before.currentSectionChunks.map { Array($0.text.utf16) })
    }

    @Test(arguments: [
        FoliateSectionTextFailure.notReady, .unknownSection, .invalidDocument,
        .extractionFailed, .sourceChanged, .invalidUnit, .webKitFailure,
        .invalidResponse, .unclassifiedEmpty,
    ])
    func foliateCheckedUnavailableLaterUnitNeverPublishesPartialText(
        failure: FoliateSectionTextFailure
    ) async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp, href: "filepos400"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: "Captured current.", locator: current, mappingPrecision: .approximate))
        let extractor = NarrationCheckedFoliateSectionProbe(
            units: ["4", "9", "2", "11"], outcomes: [
                "9": .extracted("A completed later section."),
                "2": .unavailable(failure),
                "11": .extracted("Must not skip a failed section to reach this."),
            ])
        await #expect(throws: ReadrNarrationSourceError.documentUnavailable) {
            try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
                current: current, bookKey: fp.canonicalKey, title: "Book")
        }
        #expect(extractor.checkedUnits == ["9", "2"])
        #expect(extractor.legacyUnits.isEmpty)
    }

    @Test(arguments: ["explicitOutcome", "cancelAfterEmpty"])
    func foliateCheckedCancellationStopsBeforeNextUnit(kind: String) async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp, href: "filepos400"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: "Captured current.", locator: current, mappingPrecision: .approximate))
        let outcome: FoliateSectionTextResult = kind == "explicitOutcome"
            ? .unavailable(.cancelled) : .extracted("")
        let extractor = NarrationCheckedFoliateSectionProbe(
            units: ["4", "9", "2"], outcomes: [
                "9": outcome, "2": .extracted("Must not be extracted after cancellation."),
            ])
        extractor.cancelWhenChecking = kind == "cancelAfterEmpty" ? "9" : nil
        let sections = FoliateChapterTextProvider(extractor: extractor)
        let work = Task { @MainActor in
            try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: sections, current: current,
                bookKey: fp.canonicalKey, title: "Book")
        }
        await #expect(throws: CancellationError.self) { try await work.value }
        #expect(extractor.checkedUnits == ["9"])
        #expect(extractor.legacyUnits.isEmpty)
    }

    @Test func foliateCheckedNonemptyWhitespaceIsNotUpgradedToEmptySuccess() async throws {
        let fp = fingerprint(.azw3)
        let current = try #require(Locator.validated(bookFingerprint: fp, href: "filepos400"))
        let document = AILegacyDocumentProvider(fingerprint: fp, currentSection: .init(
            sectionIndex: 4, href: current.href, title: nil,
            text: "Captured current.", locator: current, mappingPrecision: .approximate))
        let extractor = NarrationCheckedFoliateSectionProbe(
            units: ["4", "9", "2"], outcomes: [
                "9": .extracted(" \t\r\n"), "2": .extracted("Must not be reached."),
            ])
        await #expect(throws: ReadrNarrationSourceError.documentUnavailable) {
            try await ReadrNarrationSourceBuilder.foliateSource(
                provider: document, sections: FoliateChapterTextProvider(extractor: extractor),
                current: current, bookKey: fp.canonicalKey, title: "Book")
        }
        #expect(extractor.checkedUnits == ["9"])
        #expect(extractor.legacyUnits.isEmpty)
    }
}

@MainActor
private final class NarrationCheckedFoliateSectionProbe: FoliateSectionExtracting {
    let unitValues: [String]
    let outcomes: [String: FoliateSectionTextResult]
    var checkedUnits: [String] = []
    var legacyUnits: [String] = []
    var cancelWhenChecking: String?
    var onCheck: (() -> Void)?

    init(units: [String], outcomes: [String: FoliateSectionTextResult]) {
        unitValues = units
        self.outcomes = outcomes
    }

    func extractSections() async -> [TranslationUnitID] {
        unitValues.map { TranslationUnitID(kind: .foliateHref, value: $0) }
    }

    func extractSectionText(_ unit: TranslationUnitID) async -> String {
        legacyUnits.append(unit.value)
        return "The checked narration route must not invoke this legacy method."
    }

    func extractSectionTextResult(_ unit: TranslationUnitID) async
        -> FoliateSectionTextResult {
        checkedUnits.append(unit.value)
        onCheck?()
        if cancelWhenChecking == unit.value { withUnsafeCurrentTask { $0?.cancel() } }
        return outcomes[unit.value] ?? .unavailable(.unknownSection)
    }
}
#endif
