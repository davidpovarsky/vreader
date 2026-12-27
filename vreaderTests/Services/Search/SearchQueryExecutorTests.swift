// Purpose: Tests for SearchQueryExecutor — verifies FTS5 query building,
// snippet extraction, and span map lookups after extracting from SearchIndexStore.
//
// @coordinates-with: SearchQueryExecutor.swift, SearchIndexCore.swift,
//   SearchIndexStore.swift

import Testing
import Foundation
@testable import vreader

// MARK: - Fixtures

private let testFP = "query_executor_test_fp_000"

private let testUnits = [
    TextUnit(sourceUnitId: "seg:0", text: "Hello world this is a test document"),
    TextUnit(sourceUnitId: "seg:1", text: "Another segment with different words"),
    TextUnit(sourceUnitId: "seg:2", text: "CJK测试内容包含中文字符")
]

// MARK: - Tests

@Suite("SearchQueryExecutor")
struct SearchQueryExecutorTests {

    private func makeIndexedStore() throws -> SearchIndexStore {
        let store = try SearchIndexStore()
        try store.indexBook(fingerprintKey: testFP, textUnits: testUnits)
        return store
    }

    @Test("search returns hits with correct offsets")
    func searchReturnsHits() throws {
        let store = try makeIndexedStore()

        let hits = try store.search(query: "Hello", bookFingerprintKey: testFP)
        #expect(!hits.isEmpty)
        #expect(hits[0].fingerprintKey == testFP)
        #expect(hits[0].sourceUnitId == "seg:0")
        #expect(hits[0].matchStartOffsetUTF16 >= 0)
        #expect(hits[0].matchEndOffsetUTF16 > hits[0].matchStartOffsetUTF16)
    }

    @Test("search with CJK query returns results")
    func searchCJK() throws {
        let store = try makeIndexedStore()

        let hits = try store.search(query: "测试", bookFingerprintKey: testFP)
        #expect(!hits.isEmpty)
        #expect(hits[0].sourceUnitId == "seg:2")
    }

    @Test("empty query returns empty results")
    func emptyQuery() throws {
        let store = try makeIndexedStore()

        let hits = try store.search(query: "", bookFingerprintKey: testFP)
        #expect(hits.isEmpty)
    }

    @Test("snippet extraction returns context around match")
    func snippetExtraction() {
        let text = "The quick brown fox jumps over the lazy dog"
        let snippet = SearchIndexStore.extractSnippet(
            from: text, matchStart: 10, matchEnd: 15, contextChars: 10
        )
        #expect(snippet.contains("<b>"))
        #expect(snippet.contains("</b>"))
        #expect(snippet.contains("brown"))
    }

    @Test("snippet extraction with nil text returns empty")
    func snippetNilText() {
        let snippet = SearchIndexStore.extractSnippet(
            from: nil, matchStart: 0, matchEnd: 5, contextChars: 10
        )
        #expect(snippet == "")
    }

    @Test("tokenSpans returns spans for indexed book")
    func tokenSpansReturned() throws {
        let store = try makeIndexedStore()

        let spans = try store.tokenSpans(
            fingerprintKey: testFP,
            sourceUnitId: "seg:0",
            normalizedToken: "hello"
        )
        #expect(!spans.isEmpty)
        #expect(spans[0].normalizedToken == "hello")
    }

    @Test("concurrent search calls don't deadlock")
    func concurrentSearch() async throws {
        let store = try makeIndexedStore()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    _ = try? store.search(query: "test", bookFingerprintKey: testFP)
                }
            }
        }
        // If we reach here, no deadlock occurred
    }

    @Test("search respects limit parameter")
    func searchRespectsLimit() throws {
        let store = try SearchIndexStore()
        // Index multiple units with the same word
        var units: [TextUnit] = []
        for i in 0..<20 {
            units.append(TextUnit(sourceUnitId: "seg:\(i)", text: "test word repeated"))
        }
        try store.indexBook(fingerprintKey: testFP, textUnits: units)

        let hits = try store.search(query: "test", bookFingerprintKey: testFP, limit: 5)
        #expect(hits.count <= 5)
    }
    @Test("PDF hyphenated query resolves the exact adjacent source spans, not a nearby false match")
    func hyphenatedPDFQueryPreservesExactSource() throws {
        let store = try SearchIndexStore()
        let phrase = "readr-page-0017-alpha"
        let source = "readr spare page 0017 alpha. \(phrase). Another \(phrase)."
        try store.indexBook(fingerprintKey: testFP, textUnits: [
            TextUnit(sourceUnitId: "pdf:page:16", text: source)
        ])
        let hits = try store.search(query: phrase, bookFingerprintKey: testFP)
        #expect(hits.count == 2)
        #expect(hits.allSatisfy { $0.matchedText == phrase && $0.sourceUnitId == "pdf:page:16" })
        #expect(hits.allSatisfy { $0.sourceTextSHA256 == ReadrPDFSourceDigest.sha256(source) })
        #expect(hits.first?.matchStartOffsetUTF16 == (source as NSString).range(of: phrase).location)
    }

    @Test("Hebrew niqqud and maqaf use the original UTF-16 range")
    func hebrewMaqafQueryPreservesOriginalText() throws {
        let store = try SearchIndexStore()
        let source = "שָׁלוֹם נוֹסָף עוֹלָם. שָׁלוֹם־עוֹלָם."
        try store.indexBook(fingerprintKey: testFP, textUnits: [
            TextUnit(sourceUnitId: "pdf:page:0", text: source)
        ])
        let hits = try store.search(query: "שלום־עולם", bookFingerprintKey: testFP)
        #expect(hits.count == 1)
        #expect(hits.first?.matchedText == "שָׁלוֹם־עוֹלָם")
    }

    @Test("Whitespace and punctuation-only query groups never disagree with token spans")
    func mixedWhitespaceQuery() throws {
        let store = try SearchIndexStore()
        try store.indexBook(fingerprintKey: testFP, textUnits: [
            TextUnit(sourceUnitId: "pdf:page:0", text: "alpha beta")
        ])
        #expect(try store.search(query: "alpha\tbeta", bookFingerprintKey: testFP).count == 1)
        #expect(try store.search(query: "---", bookFingerprintKey: testFP).isEmpty)
    }
}

extension SearchQueryExecutorTests {
    @Test(arguments: ["\n", "\r\n", " ", ""])
    func indexedNativePDFColumnsKeepExactTextAndScopeAfterReopen(gap: String) throws {
        let core = try SearchIndexCore()
        let store = try SearchIndexStore(core: core)
        let right = "😀 אב גד" + gap
        let text = right + "הו זח גד הו"
        try store.indexBook(fingerprintKey: testFP, textUnits: [
            TextUnit(sourceUnitId: "pdf:page:0", text: text, sectionBreaks: [right.utf16.count])
        ])
        let reopened = try SearchIndexStore(core: core)
        let hits = try reopened.search(query: "גד הו", bookFingerprintKey: testFP)
        #expect(hits.count == 1)
        #expect(hits.first?.matchedText == "גד הו")
        #expect(hits.first?.matchStartOffsetUTF16 == (text as NSString).range(of: "גד הו", options: .backwards).location)
        #expect(hits.first?.sourceTextSHA256 == ReadrPDFSourceDigest.sha256(text))
        #expect(hits.first?.snippet?.contains("אב") == false)
        let other = try reopened.search(query: "אב גד", bookFingerprintKey: testFP)
        #expect(other.first?.snippet?.contains("הו") == false)
        #expect(other.first?.matchedText == "אב גד")
    }

    @Test func preBoundaryDatabaseInvalidatesOnlyOldPDFRows() throws {
        let core = try SearchIndexCore()
        try core.exec("""
            CREATE TABLE source_texts(fingerprint_key TEXT, source_unit_id TEXT, original_text TEXT,
                                      PRIMARY KEY (fingerprint_key, source_unit_id))
            """)
        try core.exec("""
            CREATE TABLE search_metadata(fingerprint_key TEXT PRIMARY KEY, indexed_at TEXT,
                                         normalization_version TEXT)
            """)
        for key in ["pdf", "txt"] {
            try core.execBind("INSERT INTO search_metadata VALUES (?, ?, ?)",
                              params: [key, "old", SearchTextNormalizer.indexVersion])
            try core.execBind("INSERT INTO source_texts VALUES (?, ?, ?)",
                              params: [key, key == "pdf" ? "pdf:page:0" : "txt:segment:0", "אב גד"])
        }
        let store = try SearchIndexStore(core: core)
        #expect(store.requiresNormalizationReindex(fingerprintKey: "pdf"))
        #expect(!store.requiresNormalizationReindex(fingerprintKey: "txt"))
        try store.indexBook(fingerprintKey: "pdf", textUnits: [TextUnit(sourceUnitId: "pdf:page:0", text: "אב גד")])
        #expect(!store.requiresNormalizationReindex(fingerprintKey: "pdf"))
    }
}

extension SearchQueryExecutorTests {
    @Test func simultaneousFirstOpensMigrateTheSameLegacyIndex() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let a = try SearchIndexCore(databasePath: path.path)
        let b = try SearchIndexCore(databasePath: path.path)
        try a.exec("CREATE TABLE source_texts(fingerprint_key TEXT, source_unit_id TEXT, original_text TEXT)")
        try a.exec("INSERT INTO source_texts VALUES ('book','pdf:page:0','דברי')")
        try await withThrowingTaskGroup(of: Void.self) { group in
            for core in [a, b] {
                group.addTask { _ = try SearchIndexStore(core: core) }
            }
            try await group.waitForAll()
        }
        for core in [a, b] {
            let rows = try core.query("SELECT original_text FROM source_texts WHERE section_breaks IS NULL",
                                      params: []) { $0.text(0) }
            #expect(rows == ["דברי"])
        }
    }
}
