#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
@testable import vreader

@Suite("Readr PDF search validates the live unlocked source before reading FTS")
@MainActor
struct ReadrPDFLiveSearchTests {
    private let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "e", count: 64),
        fileByteCount: 600, format: .pdf)

    @Test func cachedIndexIsBlockedWhileLockedAndRebuiltFromTheActualUnlockedDocument() async throws {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        try await service.indexBook(fingerprint: fingerprint,
            textUnits: [TextUnit(sourceUnitId: "pdf:page:0", text: "stale cached needle")], segmentBaseOffsets: nil)
        let original = try ReadrPDFSelectionFixture.document(texts: ["live needle first needle second"])
        let data = try #require(original.dataRepresentation(options: [
            PDFDocumentWriteOption.userPasswordOption: "fixture-user", PDFDocumentWriteOption.ownerPasswordOption: "fixture-owner"
        ]))
        let document = try #require(PDFDocument(data: data))
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let vm = makeViewModel(service)
        let session = ReadrPDFSearchIndexSession()
        await session.prepare(fingerprint: fingerprint, connection: connection,
            service: service, store: store, viewModel: vm)
        #expect(vm.sourceUnavailableReason == "Unlock this PDF to search.")
        vm.query = "needle"
        #expect(await vm.submitFirstResult() == nil)
        #expect(vm.results.isEmpty)

        #expect(document.unlock(withPassword: "fixture-user"))
        connection.connect(view)
        await session.prepare(fingerprint: fingerprint, connection: connection,
            service: service, store: store, viewModel: vm)
        #expect(vm.sourceUnavailableReason == nil)
        _ = await vm.submitFirstResult()
        #expect(vm.results.count == 2)
        let text = try #require(document.page(at: 0)?.string)
        #expect(vm.results.allSatisfy { $0.pdfTextTarget?.validatedRange(in: text) != nil })
        #expect(vm.results.allSatisfy { !$0.snippet.contains("stale") })
        #expect(view.document === document)
        vm.cancelPendingSearch()
    }

    @Test func sameFingerprintNewDocumentReplacesOldTextAndPreservesBlankPageIndices() async throws {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        let vm = makeViewModel(service)
        let session = ReadrPDFSearchIndexSession()
        let view = ReadrPDFSelectionFixture.view(document:
            try ReadrPDFSelectionFixture.document(texts: ["obsolete needle"]))
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        await session.prepare(fingerprint: fingerprint, connection: connection,
            service: service, store: store, viewModel: vm)
        let replacement = try ReadrPDFSelectionFixture.document(texts: ["", "fresh needle"])
        view.document = replacement
        connection.connect(view)
        await session.prepare(fingerprint: fingerprint, connection: connection,
            service: service, store: store, viewModel: vm)
        vm.query = "needle"
        let result = try #require(await vm.submitFirstResult())
        #expect(vm.results.count == 1)
        #expect(result.locator.page == 1)
        #expect(result.pdfTextTarget?.pageIndex == 1)
        #expect(!result.snippet.contains("obsolete"))
        vm.cancelPendingSearch()
    }

    @Test func detachClearsPreviouslyVisibleRowsAndCannotFallBackToPersistentText() async throws {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        let vm = makeViewModel(service)
        let session = ReadrPDFSearchIndexSession()
        let view = ReadrPDFSelectionFixture.view(document:
            try ReadrPDFSelectionFixture.document(texts: ["needle source"]))
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        await session.prepare(fingerprint: fingerprint, connection: connection,
            service: service, store: store, viewModel: vm)
        vm.query = "needle"
        #expect(await vm.submitFirstResult() != nil)
        connection.disconnect(view)
        await session.prepare(fingerprint: fingerprint, connection: nil,
            service: service, store: store, viewModel: vm)
        #expect(vm.sourceUnavailableReason != nil)
        #expect(vm.results.isEmpty)
        #expect(await vm.submitFirstResult() == nil)
        #expect(store.isBookIndexed(fingerprintKey: fingerprint.canonicalKey))
    }

    @Test func cancelledPreparationNeverPublishesSourceAccess() async throws {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        let vm = makeViewModel(service)
        let session = ReadrPDFSearchIndexSession()
        let view = ReadrPDFSelectionFixture.view(document:
            try ReadrPDFSelectionFixture.document(texts: ["needle source"]))
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let task = Task {
            await session.prepare(fingerprint: fingerprint, connection: connection,
                service: service, store: store, viewModel: vm)
        }
        task.cancel()
        await task.value
        #expect(vm.sourceUnavailableReason != nil)
        #expect(!store.isBookIndexed(fingerprintKey: fingerprint.canonicalKey))
        #expect(view.document != nil)
    }

    @Test func HebrewSpacingModeKeepsAllStrictMatchesAndLabelsOnlyAdditionalRanges() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts: [
            "היוצא והיוצא שהיוצא הַ יּוֹצֵא"
        ])
        let strict = try await ReadrPDFNativeFind.matches(document: document, query: "היוצא", mode: .normalized)
        let flexible = try await ReadrPDFNativeFind.matches(document: document, query: "היוצא", mode: .hebrewSpacing)
        #expect(flexible.count >= strict.count)
        #expect(flexible.filter { !$0.isPossiblePDFSpacingMatch }.count == strict.count)
        #expect(flexible.prefix(strict.count).allSatisfy { !$0.isPossiblePDFSpacingMatch })
        for hit in flexible {
            let range = try #require(hit.range)
            #expect((hit.pageText as NSString).substring(with: range) == hit.rawText)
        }
    }

    @Test func literalLiveFindKeepsReadablePage17ContextAndExactTarget() async throws {
        let text = """
        Later on this page, needle appears again.
        Unique search anchor: readr-page-0017-alpha.
        The source PDF stays unchanged when a note is saved.
        """
        let quote = "readr-page-0017-alpha"
        let document = try ReadrPDFSelectionFixture.document(texts: Array(repeating: "", count: 16) + [text])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFLiveFindSession()
        session.configure(connection: connection)
        defer {
            session.configure(connection: nil)
            connection.disconnect(view)
            view.document = nil
        }
        let nativeText = try #require(document.page(at: 16)?.string)
        let rawRange = (nativeText as NSString).range(of: quote)
        try #require(rawRange.location != NSNotFound)

        let page = try await session.search(query: quote, fingerprint: fingerprint,
                                            mode: .literal, page: 0, pageSize: 20)
        #expect(page.results.count == 1)
        let result = try #require(page.results.first)
        let target = try #require(result.pdfTextTarget)
        #expect(result.snippet
            == "Unique search anchor: readr-page-0017-alpha. The source PDF stays unchanged")
        #expect(result.locator.bookFingerprint == fingerprint)
        #expect(result.locator.page == 16 && result.locator.charOffsetUTF16 == nil)
        #expect(target.pageIndex == 16)
        #expect(target.validatedRange(in: nativeText) == rawRange)
        #expect(target.expectedText.utf16.elementsEqual(quote.utf16))
        #expect(target.pageTextSHA256 == ReadrPDFSourceDigest.sha256(nativeText))
        #expect(!result.isPossiblePDFSpacingMatch)
        #expect(view.document === document)
    }

    @Test func normalizedLiveFindKeepsReadableContextAndNativeAccentedTarget() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts: [
            "Beginning. Supercalifragilisticexpialidocious nearby café tail"
        ])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFLiveFindSession()
        session.configure(connection: connection)
        defer {
            session.configure(connection: nil)
            connection.disconnect(view)
            view.document = nil
        }
        let nativeText = try #require(document.page(at: 0)?.string)
        let rawRange = (nativeText as NSString).range(of: "café")
        try #require(rawRange.location != NSNotFound)
        let rawQuote = (nativeText as NSString).substring(with: rawRange)

        let page = try await session.search(query: "cafe", fingerprint: fingerprint,
                                            mode: .normalized, page: 0, pageSize: 20)
        #expect(page.results.count == 1)
        let result = try #require(page.results.first)
        let target = try #require(result.pdfTextTarget)
        #expect(result.snippet == "nearby café tail")
        #expect(result.locator.bookFingerprint == fingerprint)
        #expect(result.locator.page == 0 && result.locator.charOffsetUTF16 == nil)
        #expect(target.pageIndex == 0)
        #expect(target.validatedRange(in: nativeText) == rawRange)
        #expect(target.expectedText.utf16.elementsEqual(rawQuote.utf16))
        #expect(target.pageTextSHA256 == ReadrPDFSourceDigest.sha256(nativeText))
        #expect(!result.isPossiblePDFSpacingMatch)
        #expect(view.document === document)
    }

    private func makeViewModel(_ service: SearchService) -> SearchViewModel {
        SearchViewModel(searchService: service, bookFingerprint: fingerprint,
            debounceInterval: .seconds(3600), sourceUnavailableReason: "Open this PDF to search.")
    }
}
#endif


#if canImport(UIKit)
extension ReadrPDFLiveSearchTests {
    @Test(arguments: [nil, "legacy-pdf-normalization", SearchTextNormalizer.indexVersion] as [String?])
    func sameLivePDFRefreshesObsoleteNormalizationAndReusesCurrentIndex(storedVersion: String?) async throws {
        let core = try SearchIndexCore()
        let store = try SearchIndexStore(core: core)
        let service = SearchService(store: store)
        let warmVM = makeViewModel(service)
        let document = try ReadrPDFSelectionFixture.document(texts: ["Prefix שָׁלוֹם suffix"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        defer {
            warmVM.cancelPendingSearch()
            connection.disconnect(view)
            view.document = nil
        }
        let nativeText = try #require(document.page(at: 0)?.string)
        try #require(SearchTextNormalizer.normalize(nativeText).contains("שלום"),
                     "SETUP: the real PDF must retain the Hebrew query in its text layer.")
        await ReadrPDFSearchIndexSession().prepare(fingerprint: fingerprint, connection: connection,
            service: service, store: store, viewModel: warmVM)
        try #require(warmVM.sourceUnavailableReason == nil)
        let warmPage = try await service.search(query: "שלום", bookFingerprint: fingerprint, page: 0, pageSize: 20)
        let warmTarget = try #require(warmPage.results.first?.pdfTextTarget)
        try #require(warmPage.results.count == 1 && warmTarget.validatedRange(in: nativeText) != nil)
        try #require(warmTarget.expectedText.unicodeScalars.contains {
            (0x0590...0x05FF).contains($0.value) && $0.properties.generalCategory == .nonspacingMark
        }, "SETUP: the actual PDF match must retain Hebrew marks.")
        let key = fingerprint.canonicalKey
        let beforeRows = try core.query(
            "SELECT content_hash FROM search_metadata WHERE fingerprint_key = ?",
            params: [key]) { $0.text(0) }
        let contentHash = try #require(beforeRows.first)
        try #require(!contentHash.isEmpty)

        // Keep the exact live PDF and content digest; only simulate legacy version metadata.
        let stamp = "cache-reuse-control"
        try core.withLock {
            if let storedVersion {
                try core.execBind(
                    "UPDATE search_metadata SET normalization_version = ?, indexed_at = ? WHERE fingerprint_key = ?",
                    params: [storedVersion, stamp, key])
            } else {
                try core.execBind(
                    "UPDATE search_metadata SET normalization_version = NULL, indexed_at = ? WHERE fingerprint_key = ?",
                    params: [stamp, key])
            }
        }
        let shouldReuse = storedVersion == SearchTextNormalizer.indexVersion
        try #require(store.requiresNormalizationReindex(fingerprintKey: key) == !shouldReuse)
        try #require(store.contentHashMatches(fingerprintKey: key, contentHash: contentHash))

        // A new session/service models reopening a cached index, without a readyKey shortcut.
        let reopenedService = SearchService(store: store)
        let vm = makeViewModel(reopenedService)
        defer { vm.cancelPendingSearch() }
        await ReadrPDFSearchIndexSession().prepare(fingerprint: fingerprint, connection: connection,
            service: reopenedService, store: store, viewModel: vm)
        #expect(vm.sourceUnavailableReason == nil)
        #expect(!store.requiresNormalizationReindex(fingerprintKey: key))
        #expect(store.contentHashMatches(fingerprintKey: key, contentHash: contentHash))
        let afterRows = try core.query(
            "SELECT indexed_at FROM search_metadata WHERE fingerprint_key = ?",
            params: [key]) { $0.text(0) }
        let afterStamp = try #require(afterRows.first)
        #expect((afterStamp == stamp) == shouldReuse)

        vm.query = "שלום"
        let result = try #require(await vm.submitFirstResult())
        let target = try #require(result.pdfTextTarget)
        #expect(vm.results.count == 1)
        #expect(target.validatedRange(in: nativeText) == warmTarget.validatedRange(in: nativeText))
        #expect(target.expectedText.utf16.elementsEqual(warmTarget.expectedText.utf16))
        #expect(result.locator.bookFingerprint == fingerprint && result.locator.page == 0)
        #expect(view.document === document)
        #expect(document.page(at: 0)?.string?.utf16.elementsEqual(nativeText.utf16) == true)
    }
}
#endif
