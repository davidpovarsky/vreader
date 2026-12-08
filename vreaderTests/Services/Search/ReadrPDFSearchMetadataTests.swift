import Foundation
import Testing
@testable import vreader

@Suite("Readr PDF search retains original FTS match evidence")
struct ReadrPDFSearchMetadataTests {
    private let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "d", count: 64),
        fileByteCount: 1000, format: .pdf)

    @Test func repeatedOccurrencesAndLiteralMarkupRetainDistinctExactTargets() async throws {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        let source = "literal <b>markup</b> needle first and needle second"
        try await service.indexBook(fingerprint: fingerprint,
            textUnits: [TextUnit(sourceUnitId: "pdf:page:2", text: source)], segmentBaseOffsets: nil)
        let result = try await service.search(query: "needle", bookFingerprint: fingerprint, page: 0, pageSize: 20)
        #expect(result.results.count == 2)
        let first = try #require(result.results[0].pdfTextTarget)
        let second = try #require(result.results[1].pdfTextTarget)
        #expect(first.expectedText == "needle")
        #expect(second.expectedText == "needle")
        #expect(first.range.startUTF16 < second.range.startUTF16)
        #expect(second.validatedRange(in: source) == (source as NSString).range(of: "needle", options: .backwards))
        #expect(result.results.allSatisfy { $0.locator.page == 2 && $0.locator.charOffsetUTF16 == nil })
    }

    @Test(arguments: [("cafe\u{301}", "cafe"), ("שָׁלוֹם", "שלום")])
    func normalizationNeverReplacesRawIndexedMatchText(pair: (String, String)) async throws {
        let service = SearchService(store: try SearchIndexStore())
        let source = "Prefix \(pair.0) suffix"
        try await service.indexBook(fingerprint: fingerprint,
            textUnits: [TextUnit(sourceUnitId: "pdf:page:0", text: source)], segmentBaseOffsets: nil)
        let page = try await service.search(query: pair.1, bookFingerprint: fingerprint, page: 0, pageSize: 20)
        let target = try #require(page.results.first?.pdfTextTarget)
        #expect(target.expectedText.utf16.elementsEqual(pair.0.utf16))
        #expect(target.validatedRange(in: source) != nil)
        #expect(target.pageTextSHA256 == ReadrPDFSourceDigest.sha256(source))
    }

    @Test func paginationRetainsAllMatchesBeyondTheReferenceTwoHundredCap() async throws {
        let service = SearchService(store: try SearchIndexStore())
        let source = String(repeating: "needle ", count: 241)
        try await service.indexBook(fingerprint: fingerprint,
            textUnits: [TextUnit(sourceUnitId: "pdf:page:0", text: source)], segmentBaseOffsets: nil)
        var results: [SearchResult] = []
        for pageIndex in 0..<13 {
            let page = try await service.search(query: "needle", bookFingerprint: fingerprint,
                                                page: pageIndex, pageSize: 20)
            results.append(contentsOf: page.results)
            if pageIndex < 12 { #expect(page.hasMore) } else { #expect(!page.hasMore) }
        }
        #expect(results.count == 241)
        #expect(Set(results.map(\.id)).count == 241)
        #expect(results.allSatisfy { $0.pdfTextTarget?.validatedRange(in: source) != nil })
    }

    @Test func fullResultCallbackPreservesPDFEvidenceAndOldLocatorFallback() throws {
        let locator = try #require(LocatorFactory.pdf(fingerprint: fingerprint, page: 0))
        let target = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: 0, endUTF16: 6), expectedText: "needle",
            pageTextSHA256: ReadrPDFSourceDigest.sha256("needle"))
        let result = SearchResult(id: "match", snippet: "needle", locator: locator,
            sourceContext: "Page 1", pdfTextTarget: target)
        var received: SearchResult?
        var legacy: Locator?
        let rich = SearchViewActions(onCancel: {}, onNavigate: { legacy = $0 },
            onNavigateResult: { received = $0 })
        rich.navigate(to: result)
        #expect(received == result)
        #expect(legacy == nil)
        SearchViewActions(onCancel: {}, onNavigate: { legacy = $0 }).navigate(to: result)
        #expect(legacy == locator)
    }

    @Test func nativeFindIncludesPrefixedHebrewAndNormalizedFindRetainsMarks() {
        let text = "היוצא והיוצא שהיוצא הַיּוֹצֵא 😀 היוצא"
        let source = text as NSString
        let literal = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: false)
        let normalized = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true)
        #expect(literal.map { source.substring(with: $0) } == Array(repeating: "היוצא", count: 4))
        #expect(normalized.map { source.substring(with: $0) } == ["היוצא", "היוצא", "היוצא", "הַיּוֹצֵא", "היוצא"])
        #expect(Set(normalized.map(\.location)).count == 5)
    }

    @Test func HebrewSpacingRecoveryIsOptInAndRetainsActualPDFCharacters() {
        let text = "הַ יּוֹצֵא והיוצא שהיוצא היוצא והיוצא"
        let strict = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true)
        let flexible = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true,
                                                   recoverHebrewSpacing: true)
        #expect(strict.count == 4)
        #expect(flexible.count == 5)
        #expect(Set(strict).isSubset(of: Set(flexible)))
        #expect((text as NSString).substring(with: flexible[0]) == "הַ יּוֹצֵא")
    }

    @Test(arguments: ["ה יוצא", "הַ  יּוֹצֵא", "הַ\nיּוֹצֵא", "הַ\tיּוֹצֵא"])
    func HebrewSpacingRecoveryDoesNotJoinUnmarkedOrMultilineBoundaries(text: String) {
        #expect(ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true,
                                             recoverHebrewSpacing: true).isEmpty)
    }

    @Test func nativeFindDoesNotCapOccurrencesAndSnippetsPreserveGraphemes() {
        let text = "😀 " + Array(repeating: "needle", count: 241).joined(separator: " ")
        let matches = ReadrPDFSearchRanges.ranges(of: "needle", in: text, normalized: false)
        #expect(matches.count == 241)
        #expect(matches.first?.location == 3)
        #expect(matches.last.map { (text as NSString).substring(with: $0) } == "needle")
        #expect(ReadrPDFSearchRanges.ranges(of: "", in: text, normalized: true).isEmpty)
        #expect(ReadrPDFSearchRanges.snippet(in: "😀 needle\nsecond line", range: NSRange(location: 3, length: 6)).contains("needle second line"))
    }
    @Test func snippetKeepsPointedHebrewLiteralMarkupAndExactUTF16Range() throws {
        let text = "A deliberately overlong introduction 😀 <b>וְהַיּוֹצֵא</b> ש״ס סוף."
        let ranges = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true)
        #expect(ranges.count == 1)
        let range = try #require(ranges.first)

        // This independently counted offset includes the emoji's two UTF-16 code units.
        #expect(range == NSRange(location: 45, length: 9))
        #expect((text as NSString).substring(with: range).utf16.elementsEqual("הַיּוֹצֵא".utf16))
        #expect(ReadrPDFSearchRanges.snippet(in: text, range: range).utf16.elementsEqual(
            "introduction 😀 <b>וְהַיּוֹצֵא</b> ש״ס סוף.".utf16))
    }

}
