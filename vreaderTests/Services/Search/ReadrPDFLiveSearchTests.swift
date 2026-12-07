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

    private func makeViewModel(_ service: SearchService) -> SearchViewModel {
        SearchViewModel(searchService: service, bookFingerprint: fingerprint,
            debounceInterval: .seconds(3600), sourceUnavailableReason: "Open this PDF to search.")
    }
}
#endif
