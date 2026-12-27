import Foundation
import Testing
@testable import vreader

@Suite("FTS compatibility matches preserve original source")
struct SearchIndexStoreCompatibilityTests {
    private let fingerprint = "pdf:compatibility-regression:1"
    private let unitID = "pdf:page:0"

    @Test func fractionQueryFindsTheOriginalFractionOnce() throws {
        try assertOriginalMatch(source: "אב 😀 ½ כוס", query: "½", literal: "½")
    }

    @Test func trademarkQueryFindsTheOriginalSymbol() throws {
        try assertOriginalMatch(source: "אב 😀 ™ שלום", query: "tm", literal: "™")
    }

    @Test func compatibilityCJKQueryPreservesTokenOrderAndOriginalRange() throws {
        let source = "אב 😀 ㍿ שלום"
        let store = try indexed(source)
        let expectedRange = (source as NSString).range(of: "㍿")
        let spans = try store.tokenSpans(fingerprintKey: fingerprint, sourceUnitId: unitID)
            .filter { $0.startOffsetUTF16 == expectedRange.location }
        #expect(spans.map(\.normalizedToken) == ["株", "式", "会", "社"])
        let hits = try store.search(query: "㍿", bookFingerprintKey: fingerprint)
        #expect(hits.count == 1)
        #expect(hits.first?.matchedText == "㍿")
        #expect(hits.first?.matchStartOffsetUTF16 == expectedRange.location)
        #expect(hits.first?.matchEndOffsetUTF16 == NSMaxRange(expectedRange))
        #expect(hits.first?.sourceTextSHA256 == ReadrPDFSourceDigest.sha256(source))
    }

    @Test func repeatedFractionMatchesRemainDistinctAndExact() throws {
        let source = "½ / ½"
        let store = try indexed(source)
        let hits = try store.search(query: "½", bookFingerprintKey: fingerprint)
        #expect(hits.count == 2)
        #expect(hits.map(\.matchStartOffsetUTF16) == [0, 4])
        #expect(hits.map(\.matchEndOffsetUTF16) == [1, 5])
        #expect(hits.allSatisfy { $0.matchedText == "½" })
    }

    @Test func compatibilityJamoQueryReturnsBothOriginalCodeUnits() throws {
        try assertOriginalMatch(source: "אב 😀 ㄱㅏ שלום", query: "가", literal: "ㄱㅏ")
    }

    @Test func markedJamoQueryUsesCanonicalKeyAndOriginalSource() throws {
        try assertOriginalMatch(source: "ᄀ\u{301}ᅡ", query: "가", literal: "ᄀ\u{301}ᅡ")
    }

    @Test func logicalHebrewCitationsKeepTheirBracketsInIndexedSnippets() throws {
        for source in ["גואל (זוה״ק ח״ב קטו:) והיות", "(פרק מו)"] {
            let store = try indexed(source)
            let hits = try store.search(query: source, bookFingerprintKey: fingerprint)
            #expect(hits.count == 1)
            let snippet = try #require(hits.first?.snippet)
            #expect(snippet.replacingOccurrences(of: "<b>", with: "")
                .replacingOccurrences(of: "</b>", with: "") == source)
        }
    }

    @Test func versionFourPDFsRefreshOnceForConservativeBracketRepair() throws {
        let core = try SearchIndexCore()
        let store = try SearchIndexStore(core: core)
        try store.indexBook(fingerprintKey: fingerprint, textUnits: [
            TextUnit(sourceUnitId: unitID, text: "אם 3 <2 וגם 1> 4 (דף)")
        ])
        try core.execBind(
            "UPDATE search_metadata SET normalization_version = ? WHERE fingerprint_key = ?",
            params: ["compatibility-spans-4", fingerprint])
        #expect(store.requiresNormalizationReindex(fingerprintKey: fingerprint))
        let corrected = "אם 3 >2 וגם 1< 4 (דף)"
        try store.indexBook(fingerprintKey: fingerprint, textUnits: [
            TextUnit(sourceUnitId: unitID, text: corrected)
        ])
        #expect(!store.requiresNormalizationReindex(fingerprintKey: fingerprint))
        let hit = try store.search(query: "דף", bookFingerprintKey: fingerprint).first
        #expect(hit?.sourceTextSHA256 == ReadrPDFSourceDigest.sha256(corrected))
    }

    @Test(arguments: ["txt", "md", "epub", "pdf"])
    func previousNormalizationVersionRequiresReindex(format: String) throws {
        let core = try SearchIndexCore()
        let store = try SearchIndexStore(core: core)
        let key = "\(format):compatibility-regression:1"
        let units = [TextUnit(sourceUnitId: unitID, text: "שָׁלוֹם ½")]
        try store.indexBook(fingerprintKey: key, textUnits: units)
        #expect(!store.requiresNormalizationReindex(fingerprintKey: key))
        try core.execBind(
            "UPDATE search_metadata SET normalization_version = ? WHERE fingerprint_key = ?",
            params: ["hebrew-marks-1", key])
        #expect(store.requiresNormalizationReindex(fingerprintKey: key))
        #expect(!store.requiresReindex(fingerprintKey: key))
        try store.indexBook(fingerprintKey: key, textUnits: units)
        #expect(!store.requiresNormalizationReindex(fingerprintKey: key))
    }

    private func indexed(_ source: String) throws -> SearchIndexStore {
        let store = try SearchIndexStore()
        try store.indexBook(fingerprintKey: fingerprint, textUnits: [
            TextUnit(sourceUnitId: unitID, text: source)
        ])
        return store
    }

    private func assertOriginalMatch(source: String, query: String, literal: String) throws {
        let store = try indexed(source)
        let expectedRange = (source as NSString).range(of: literal)
        let hits = try store.search(query: query, bookFingerprintKey: fingerprint)
        #expect(hits.count == 1)
        #expect(hits.first?.matchedText?.utf8.elementsEqual(literal.utf8) == true)
        #expect(hits.first?.matchStartOffsetUTF16 == expectedRange.location)
        #expect(hits.first?.matchEndOffsetUTF16 == NSMaxRange(expectedRange))
        #expect(hits.first?.sourceTextSHA256 == ReadrPDFSourceDigest.sha256(source))
    }
}
