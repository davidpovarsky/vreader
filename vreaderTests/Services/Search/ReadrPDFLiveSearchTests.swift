#if canImport(UIKit)
import Foundation
import PDFKit
import UIKit
import Testing
@testable import vreader

@Suite("Readr PDF search validates the live unlocked source before reading FTS", .serialized)
@MainActor
struct ReadrPDFLiveSearchTests {
    // Each search case owns a real PDFKit view. Return only a weak witness
    // from the fixture scope so deferred rendering finishes before the next
    // case measures lifetime. The unconnected control retains its own deadline.
    private let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "e", count: 64),
        fileByteCount: 600, format: .pdf)

    @Test func cachedIndexIsBlockedWhileLockedAndRebuiltFromTheActualUnlockedDocument() async throws {
        try await withAsyncPDFKitTestViews { views in
            let store = try SearchIndexStore()
            let service = SearchService(store: store)
            try await service.indexBook(fingerprint: fingerprint,
                textUnits: [TextUnit(sourceUnitId: "pdf:page:0", text: "stale cached needle")], segmentBaseOffsets: nil)
            let document = try autoreleasepool {
                let original = try ReadrPDFSelectionFixture.document(texts: ["live needle first needle second"])
                let data = try #require(original.dataRepresentation(options: [
                    PDFDocumentWriteOption.userPasswordOption: "fixture-user", PDFDocumentWriteOption.ownerPasswordOption: "fixture-owner"
                ]))
                return try #require(PDFDocument(data: data))
            }
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            let vm = makeViewModel(service)
            let session = ReadrPDFSearchIndexSession()
            defer {
                vm.cancelPendingSearch()
                connection.disconnect(view)
            }
            autoreleasepool { connection.connect(view) }
            await session.prepare(fingerprint: fingerprint, connection: connection,
                service: service, store: store, viewModel: vm)
            #expect(vm.sourceUnavailableReason == "Unlock this PDF to search.")
            vm.query = "needle"
            #expect(await vm.submitFirstResult() == nil)
            #expect(vm.results.isEmpty)

            autoreleasepool {
                #expect(document.unlock(withPassword: "fixture-user"))
                connection.connect(view)
            }
            await session.prepare(fingerprint: fingerprint, connection: connection,
                service: service, store: store, viewModel: vm)
            #expect(vm.sourceUnavailableReason == nil)
            _ = await vm.submitFirstResult()
            #expect(vm.results.count == 2)
            try autoreleasepool {
                let text = try #require(document.page(at: 0)?.string)
                #expect(vm.results.allSatisfy { $0.pdfTextTarget?.validatedRange(in: text) != nil })
                #expect(vm.results.allSatisfy { !$0.snippet.contains("stale") })
                #expect(view.document === document)
            }
        }
    }

    @Test func sameFingerprintNewDocumentReplacesOldTextAndPreservesBlankPageIndices() async throws {
        let witness = try await exercise_sameFingerprintNewDocumentReplacesOldTextAndPreservesBlankPageIndices()
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_sameFingerprintNewDocumentReplacesOldTextAndPreservesBlankPageIndices() async throws -> PDFKitFixtureViewWitness {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        let vm = makeViewModel(service)
        let session = ReadrPDFSearchIndexSession()
        let view = ReadrPDFSelectionFixture.view(document:
            try ReadrPDFSelectionFixture.document(texts: ["obsolete needle"]))
        let connection = ReadrPDFViewConnection()
        defer {
            connection.disconnect(view)
            view.document = nil
        }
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
        return PDFKitFixtureViewWitness(view)
    }

    @Test func detachClearsPreviouslyVisibleRowsAndCannotFallBackToPersistentText() async throws {
        let witness = try await exercise_detachClearsPreviouslyVisibleRowsAndCannotFallBackToPersistentText()
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_detachClearsPreviouslyVisibleRowsAndCannotFallBackToPersistentText() async throws -> PDFKitFixtureViewWitness {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        let vm = makeViewModel(service)
        let session = ReadrPDFSearchIndexSession()
        let view = ReadrPDFSelectionFixture.view(document:
            try ReadrPDFSelectionFixture.document(texts: ["needle source"]))
        let connection = ReadrPDFViewConnection()
        defer {
            connection.disconnect(view)
            view.document = nil
        }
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
        return PDFKitFixtureViewWitness(view)
    }

    @Test func cancelledPreparationNeverPublishesSourceAccess() async throws {
        let witness = try await exercise_cancelledPreparationNeverPublishesSourceAccess()
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_cancelledPreparationNeverPublishesSourceAccess() async throws -> PDFKitFixtureViewWitness {
        let store = try SearchIndexStore()
        let service = SearchService(store: store)
        let vm = makeViewModel(service)
        let session = ReadrPDFSearchIndexSession()
        let view = ReadrPDFSelectionFixture.view(document:
            try ReadrPDFSelectionFixture.document(texts: ["needle source"]))
        let connection = ReadrPDFViewConnection()
        defer {
            connection.disconnect(view)
            view.document = nil
        }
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
        return PDFKitFixtureViewWitness(view)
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
        let witness = try await exercise_literalLiveFindKeepsReadablePage17ContextAndExactTarget()
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_literalLiveFindKeepsReadablePage17ContextAndExactTarget() async throws -> PDFKitFixtureViewWitness {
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
        return PDFKitFixtureViewWitness(view)
    }

    @Test func normalizedLiveFindKeepsReadableContextAndNativeAccentedTarget() async throws {
        let witness = try await exercise_normalizedLiveFindKeepsReadableContextAndNativeAccentedTarget()
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_normalizedLiveFindKeepsReadableContextAndNativeAccentedTarget() async throws -> PDFKitFixtureViewWitness {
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
        return PDFKitFixtureViewWitness(view)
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
        let witness = try await exercise_sameLivePDFRefreshesObsoleteNormalizationAndReusesCurrentIndex(storedVersion: storedVersion)
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_sameLivePDFRefreshesObsoleteNormalizationAndReusesCurrentIndex(storedVersion: String?) async throws -> PDFKitFixtureViewWitness {
        let core = try SearchIndexCore()
        let store = try SearchIndexStore(core: core)
        let service = SearchService(store: store)
        let warmVM = makeViewModel(service)
        // PDFKit inserts a word break after the pointed shin with the iOS 27
        // system fallback font. This font keeps the source glyphs contiguous.
        let hebrew = try #require(UIFont(name: "ArialHebrew", size: 18))
        let document = try ReadrPDFSelectionFixture.document(texts: ["Prefix שָׁלוֹם suffix"], font: hebrew)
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
        return PDFKitFixtureViewWitness(view)
    }
}
#endif


#if canImport(UIKit)
extension ReadrPDFLiveSearchTests {
    @Test func cancellableLiteralFindKeepsMoreThan200SubstringHitsAndExactUTF16Targets() async throws {
        let texts = (0..<257).map { "Page \($0) before preNeedleSuffix after." }
        let document = try ReadrPDFSelectionFixture.document(texts: texts)
        let expected = document.findString("needle", withOptions: .caseInsensitive)
        try #require(expected.count == 257, "SETUP: the real PDF must contain all 257 native matches.")
        let hits = try await ReadrPDFNativeFind.matches(document: document,
            query: "needle", mode: .literal)
        #expect(hits.count == expected.count)
        #expect(hits.map(\.pageIndex) == Array(0..<257))
        for hit in hits {
            let range = try #require(hit.range)
            #expect((hit.pageText as NSString).substring(with: range) == hit.rawText)
            #expect(hit.rawText == "Needle")
            #expect(hit.snippet.contains("preNeedleSuffix"))
            #expect(!hit.isPossiblePDFSpacingMatch)
        }
        #expect(!document.isFinding)

        let unicode = try ReadrPDFSelectionFixture.document(texts: ["😀 e\u{301} prefix needle suffix"])
        let pageText = try #require(unicode.page(at: 0)?.string)
        try #require(pageText.contains("😀"), "SETUP: the actual PDF must preserve the supplementary scalar.")
        let nativeRange = (pageText as NSString).range(of: "needle")
        try #require(nativeRange.location != NSNotFound)
        let unicodeHits = try await ReadrPDFNativeFind.matches(document: unicode,
            query: "needle", mode: .literal)
        let hit = try #require(unicodeHits.first)
        #expect(unicodeHits.count == 1)
        #expect(hit.range == nativeRange)
        #expect(hit.rawText == "needle")
        #expect((hit.pageText as NSString).substring(with: nativeRange) == hit.rawText)
    }

    @Test func alreadyCancelledLiteralRequestDoesNotStartNativeFind() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["ALPHATRACE"])
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer { probe.stop() }
        let task = Task { @MainActor in
            await literalNativeOutcome(document: document, query: "ALPHATRACE")
        }
        task.cancel()
        #expect(await task.value == .cancelled)
        #expect(probe.begins == 0)
        #expect(probe.ends == 0)
        #expect(!document.isFinding)
    }

    @Test func cancellationFromRealBeginCallbackCompletesOnceAndDrainsBeforeReuse() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts:
            Array(repeating: "ALPHATRACE GAMMATRACE", count: 384))
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer { probe.stop() }
        var task: Task<ReadrPDFLiteralNativeOutcome, Never>?
        probe.onFirstBegin = { task?.cancel() }
        task = Task { @MainActor in
            await literalNativeOutcome(document: document, query: "ALPHATRACE")
        }
        let started = try #require(task)
        #expect(await started.value == .cancelled)
        try #require(probe.findingAtFirstBegin == true,
                     "The cancellation must be triggered by a real active begin callback.")
        try await waitForLiteralNativeCondition { probe.ends == 1 && !document.isFinding }
        #expect(probe.begins == 1)
        #expect(probe.matchTexts.filter { $0 == "ALPHATRACE" }.count < 384,
                "Cancelling an active native find must stop it before all fixture matches arrive.")

        let next = try await ReadrPDFNativeFind.matches(document: document,
            query: "GAMMATRACE", mode: .literal)
        #expect(next.count == 384)
        #expect(next.allSatisfy { $0.rawText == "GAMMATRACE" })
        #expect(probe.begins == 2 && probe.ends == 2)
        #expect(!document.isFinding)
        task = nil
    }

    @Test func waitingLiteralCancellationAndRapidReplacementDoNotMixNativeQueries() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts:
            Array(repeating: "ALPHATRACE BETATRACE GAMMATRACE", count: 512))
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer { probe.stop() }
        let alpha = Task { @MainActor in
            await literalNativeOutcome(document: document, query: "ALPHATRACE")
        }
        try await waitForLiteralNativeCondition { probe.begins == 1 }
        try #require(document.isFinding,
                     "SETUP: ALPHA must still own an actual running PDFKit find.")
        var betaEntered = false
        let beta = Task { @MainActor in
            betaEntered = true
            return await literalNativeOutcome(document: document, query: "BETATRACE")
        }
        try await waitForLiteralNativeCondition { betaEntered }
        try #require(probe.begins == 1 && document.isFinding,
                     "SETUP: BETA entered while ALPHA is active and must not begin concurrently.")
        beta.cancel()
        alpha.cancel()
        let gamma = Task { @MainActor in
            await literalNativeOutcome(document: document, query: "GAMMATRACE")
        }
        #expect(await beta.value == .cancelled)
        #expect(await alpha.value == .cancelled)
        #expect(await gamma.value == .completed(
            texts: Array(repeating: "GAMMATRACE", count: 512), pages: Array(0..<512)))
        #expect(probe.matchTexts.filter { $0 == "ALPHATRACE" }.count < 512)
        #expect(probe.matchTexts.allSatisfy { $0 == "ALPHATRACE" || $0 == "GAMMATRACE" })
        #expect(probe.begins == 2 && probe.ends == 2)
        #expect(!document.isFinding)
    }

    @Test func unrelatedNativeFindIsNeverCancelledOrAdopted() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts:
            Array(repeating: "FOREIGNTOKEN OWNERTOKEN", count: 384))
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer { probe.stop() }
        document.beginFindString("FOREIGNTOKEN", withOptions: .caseInsensitive)
        try #require(document.isFinding, "SETUP: the foreign native find must be active.")
        let requested = await literalNativeOutcome(document: document, query: "OWNERTOKEN")
        try await waitForLiteralNativeCondition { !document.isFinding && probe.ends > 0 }
        #expect(probe.matchTexts.filter { $0 == "FOREIGNTOKEN" }.count == 384,
                "The new adapter must not cancel, truncate, or adopt another caller's search.")
        switch requested {
        case .cancelled:
            #expect(probe.begins == 1 && probe.ends == 1)
        case .completed(let texts, let pages):
            // It is legitimate to start after the foreign operation naturally
            // ended before this request was admitted.
            #expect(texts == Array(repeating: "OWNERTOKEN", count: 384))
            #expect(pages == Array(0..<384))
            #expect(probe.begins == 2 && probe.ends == 2)
        case .failed(let message):
            Issue.record("Unexpected native error: \(message)")
        }
    }

    @Test func liveLiteralReplacementRejectsTheOldDocumentAndUnlockRemainsRequired() async throws {
        let witness = try await exercise_liveLiteralReplacementRejectsTheOldDocumentAndUnlockRemainsRequired()
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_liveLiteralReplacementRejectsTheOldDocumentAndUnlockRemainsRequired() async throws -> PDFKitFixtureViewWitness {
        let original = try ReadrPDFSelectionFixture.document(texts:
            Array(repeating: "OLDNEEDLE", count: 384))
        let replacement = try ReadrPDFSelectionFixture.document(texts: ["NEWNEEDLE"])
        let view = ReadrPDFSelectionFixture.view(document: original)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFLiveFindSession()
        session.configure(connection: connection)
        let probe = ReadrPDFLiteralNativeProbe(document: original)
        defer {
            probe.stop()
            session.configure(connection: nil)
            connection.disconnect(view)
            view.document = nil
        }
        probe.onFirstBegin = {
            view.document = replacement
            connection.connect(view)
            session.configure(connection: connection)
        }
        var oldCancelled = false
        do {
            _ = try await session.search(query: "OLDNEEDLE", fingerprint: fingerprint,
                mode: .literal, page: 0, pageSize: 20)
            Issue.record("A replaced document must not publish an old literal result.")
        } catch is CancellationError { oldCancelled = true }
        #expect(oldCancelled)
        try await waitForLiteralNativeCondition { !original.isFinding && probe.ends == 1 }
        let fresh = try await session.search(query: "NEWNEEDLE", fingerprint: fingerprint,
            mode: .literal, page: 0, pageSize: 20)
        #expect(fresh.results.count == 1)
        #expect(fresh.results.first?.pdfTextTarget?.expectedText == "NEWNEEDLE")
        #expect(view.document === replacement)

        let bytes = try #require(replacement.dataRepresentation(options: [
            PDFDocumentWriteOption.userPasswordOption: "literal-user",
            PDFDocumentWriteOption.ownerPasswordOption: "literal-owner"
        ]))
        let locked = try #require(PDFDocument(data: bytes))
        try #require(locked.isLocked)
        view.document = locked
        connection.connect(view)
        session.configure(connection: connection)
        do {
            _ = try await session.search(query: "NEWNEEDLE", fingerprint: fingerprint,
                mode: .literal, page: 0, pageSize: 20)
            Issue.record("A locked live document must not start literal search.")
        } catch is CancellationError {}
        #expect(!locked.isFinding)
        try #require(locked.unlock(withPassword: "literal-user"))
        connection.connect(view)
        session.configure(connection: connection)
        let unlocked = try await session.search(query: "NEWNEEDLE", fingerprint: fingerprint,
            mode: .literal, page: 0, pageSize: 20)
        #expect(unlocked.results.count == 1)
        #expect(unlocked.results.first?.pdfTextTarget?.expectedText == "NEWNEEDLE")
        #expect(view.document === locked)
        return PDFKitFixtureViewWitness(view)
    }

    @Test func cancelledLiteralLifetimeReleasesItsSourceClosureAndLeavesForeignReuseIntact() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts:
            Array(repeating: "ALPHATRACE GAMMATRACE", count: 384))
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer { probe.stop() }
        var witness: ReadrPDFLiteralLifetimeWitness? = ReadrPDFLiteralLifetimeWitness()
        weak var weakWitness = witness
        var task: Task<ReadrPDFLiteralNativeOutcome, Never>?
        probe.onFirstBegin = { task?.cancel() }
        do {
            let captured = try #require(witness)
            task = Task { @MainActor [captured] in
                await literalNativeOutcome(document: document, query: "ALPHATRACE",
                    isCurrent: { captured.isCurrent })
            }
        }
        #expect(await task?.value == .cancelled)
        task = nil
        witness = nil
        probe.onFirstBegin = nil
        try await waitForLiteralNativeCondition { probe.ends == 1 && !document.isFinding }
        #expect(weakWitness == nil,
                "The finished/cancelled operation must not retain its source-validation closure.")

        // This is an actual subsequent foreign operation. A stale owned observer
        // must neither cancel it nor treat its callbacks as the old request.
        document.beginFindString("GAMMATRACE", withOptions: .caseInsensitive)
        try await waitForLiteralNativeCondition { probe.ends == 2 && !document.isFinding }
        #expect(probe.matchTexts.filter { $0 == "GAMMATRACE" }.count == 384)
    }

    private func literalNativeOutcome(document: PDFDocument, query: String,
                                      isCurrent: @escaping @MainActor () -> Bool = { true }) async
        -> ReadrPDFLiteralNativeOutcome {
        do {
            let hits = try await ReadrPDFNativeFind.matches(document: document,
                query: query, mode: .literal, isCurrent: isCurrent)
            return .completed(texts: hits.map(\.rawText), pages: hits.map(\.pageIndex))
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(String(describing: error))
        }
    }

    private func waitForLiteralNativeCondition(
        _ condition: @escaping @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition() {
            guard ContinuousClock.now < deadline else {
                throw ReadrPDFLiteralNativeWaitFailure.deadline
            }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
    }
}

private enum ReadrPDFLiteralNativeOutcome: Equatable, Sendable {
    case completed(texts: [String], pages: [Int])
    case cancelled
    case failed(String)
}

private enum ReadrPDFLiteralNativeWaitFailure: Error { case deadline }

@MainActor
private final class ReadrPDFLiteralLifetimeWitness {
    let isCurrent = true
}

/// A passive recorder of actual PDFKit notifications, not a PDF/search mock.
@MainActor
private final class ReadrPDFLiteralNativeProbe: NSObject {
    var begins = 0
    var ends = 0
    var matchTexts: [String] = []
    var findingAtFirstBegin: Bool?
    var onFirstBegin: (@MainActor () -> Void)?

    init(document: PDFDocument) {
        super.init()
        for name in [Notification.Name.PDFDocumentDidBeginFind,
                     .PDFDocumentDidFindMatch, .PDFDocumentDidEndFind] {
            NotificationCenter.default.addObserver(self,
                selector: #selector(receive(_:)), name: name, object: document)
        }
    }

    func stop() {
        NotificationCenter.default.removeObserver(self)
        onFirstBegin = nil
    }

    @objc nonisolated private func receive(_ note: Notification) {
        precondition(Thread.isMainThread,
                     "Native regression requires actual main-thread PDFKit notifications.")
        let name = note.name.rawValue
        let finding = (note.object as? PDFDocument)?.isFinding
        let text = (note.userInfo?["PDFDocumentFoundSelection"] as? PDFSelection)?.string
        MainActor.assumeIsolated { [self, name, finding, text] in
            if name == Notification.Name.PDFDocumentDidBeginFind.rawValue {
                begins += 1
                if begins == 1 {
                    findingAtFirstBegin = finding
                    onFirstBegin?()
                }
            } else if name == Notification.Name.PDFDocumentDidEndFind.rawValue {
                ends += 1
            } else if let text {
                matchTexts.append(text)
            }
        }
    }
}
#endif


#if canImport(UIKit)
import UIKit

extension ReadrPDFLiveSearchTests {
    @Test func zeroPageLiteralFindDoesNotAwaitNativeCallbacksAndRetainsSourceGuards() async throws {
        let document = PDFDocument()
        try #require(document.pageCount == 0 && !document.isLocked && document.allowsCopying)
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer { probe.stop() }

        let hits = try await ReadrPDFNativeFind.matches(document: document,
            query: "LATERNEEDLE", mode: .literal)
        #expect(hits.isEmpty)
        #expect(probe.begins == 0 && probe.ends == 0)
        #expect(!document.isFinding)
        #expect(await literalNativeOutcome(document: document, query: "LATERNEEDLE",
            isCurrent: { false }) == .cancelled)

        let cancelled = Task { @MainActor in
            await literalNativeOutcome(document: document, query: "LATERNEEDLE")
        }
        cancelled.cancel()
        #expect(await cancelled.value == .cancelled)
        #expect(probe.begins == 0 && probe.ends == 0)

        // Reuse the same real PDFDocument after adding a glyph-bearing page.
        // Returning empty must not leave a retained or quarantined find lane.
        let populated = try ReadrPDFSelectionFixture.document(texts: ["LATERNEEDLE"])
        document.insert(try #require(populated.page(at: 0)), at: 0)
        try #require(document.pageCount == 1)
        let later = try await ReadrPDFNativeFind.matches(document: document,
            query: "LATERNEEDLE", mode: .literal)
        #expect(later.count == 1)
        #expect(later.first?.rawText == "LATERNEEDLE")
        #expect(probe.begins == 1 && probe.ends == 1)
        #expect(!document.isFinding)
    }

    @Test func noMatchLiteralFindDrainsItsRealEndBeforeTheNextQuery() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts:
            ["First PRESENTTOKEN page", "Second PRESENTTOKEN page"])
        try #require(document.pageCount == 2)
        for index in 0..<2 {
            let text = try #require(document.page(at: index)?.string)
            try #require(text.contains("PRESENTTOKEN") && !text.contains("ABSENTTOKEN"))
        }
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer { probe.stop() }

        let absent = try await ReadrPDFNativeFind.matches(document: document,
            query: "ABSENTTOKEN", mode: .literal)
        #expect(absent.isEmpty)
        #expect(probe.begins == 1 && probe.ends == 1)
        #expect(probe.matchTexts.isEmpty)
        #expect(!document.isFinding)

        let present = try await ReadrPDFNativeFind.matches(document: document,
            query: "PRESENTTOKEN", mode: .literal)
        #expect(present.map(\.pageIndex) == [0, 1])
        #expect(present.map(\.rawText) == ["PRESENTTOKEN", "PRESENTTOKEN"])
        #expect(probe.begins == 2 && probe.ends == 2)
        #expect(!document.isFinding)
    }

    @Test func ownedNativeViewportPreservesApplicationFindThroughPresentationAndDocumentReuse() async throws {
        let witness = try await exercise_ownedNativeViewportPreservesApplicationFindThroughPresentationAndDocumentReuse()
        try await drainPDFKitFixtureViews([witness])
    }

    private func exercise_ownedNativeViewportPreservesApplicationFindThroughPresentationAndDocumentReuse() async throws -> PDFKitFixtureViewWitness {
        let document = try ReadrPDFSelectionFixture.document(texts:
            ["First OWNEDNEEDLE source", "Second OWNEDNEEDLE source"])
        let replacement = try ReadrPDFSelectionFixture.document(texts: ["REPLACEMENTNEEDLE"])
        // Match the bridge's no-argument creation route; the frame is then
        // supplied by the existing owned native surface.
        let view = ReadrPDFViewportView()
        #expect(!view.isFindInteractionEnabled)
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.document = document
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        view.viewportConnection = connection
        let session = ReadrPDFLiveFindSession()
        session.configure(connection: connection)

        let surface = ReadrPDFNativeSurfaceView(pdfView: view)
        surface.frame = CGRect(x: 0, y: 0, width: 600, height: 800)
        surface.updatePresentation(showsThumbnails: false, footerHeight: 0,
            hidesNativePDF: false, thumbnailBackgroundColor: .white, separatorColor: .gray)
        // The window/owner/teardown pattern is the existing native viewport
        // fixture's real UIKit setup. This is not a keyboard-event substitute.
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        let host = UIViewController()
        window.rootViewController = host
        host.view.addSubview(surface)
        window.isHidden = false
        window.layoutIfNeeded()
        surface.layoutIfNeeded()
        let coordinator = PDFViewBridge.Coordinator(readerToken: UUID())
        coordinator.pdfView = view
        coordinator.viewConnection = connection
        let probe = ReadrPDFLiteralNativeProbe(document: document)
        defer {
            probe.stop()
            session.configure(connection: nil)
            PDFViewBridge.dismantleUIView(surface, coordinator: coordinator)
            view.document = nil
            surface.removeFromSuperview()
            window.isHidden = true
            window.rootViewController = nil
        }
        try #require(view.window === window && connection.pdfView === view)
        try #require(surface.pdfView === view && view.document === document)
        let identity = try #require(connection.documentIdentity)
        let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0, 1])
        view.currentSelection = selection
        let selectedText = try #require(selection.string)

        // Attempt enabling the competing interaction through a base-typed
        // reference, both before and from the real native begin callback.
        // The actual superclass getter must still report it disabled.
        let baseView: PDFView = view
        baseView.isFindInteractionEnabled = true
        #expect(!baseView.isFindInteractionEnabled)
        probe.onFirstBegin = { baseView.isFindInteractionEnabled = true }
        let found = try await session.search(query: "OWNEDNEEDLE", fingerprint: fingerprint,
            mode: .literal, page: 0, pageSize: 20)
        #expect(found.results.count == 2)
        #expect(found.results.allSatisfy { $0.pdfTextTarget?.expectedText == "OWNEDNEEDLE" })
        #expect(probe.begins == 1 && probe.ends == 1)
        #expect(!baseView.isFindInteractionEnabled && !document.isFinding)
        #expect(view.currentSelection?.string == selectedText)
        #expect(connection.documentIdentity == identity)

        // Existing native navigation and presentation updates keep the same
        // view/document. No find-responder override replaces these actions.
        let destination = try #require(document.page(at: 1))
        view.go(to: destination)
        #expect(view.currentPage === destination)
        surface.updatePresentation(showsThumbnails: false, footerHeight: 24,
            hidesNativePDF: true, thumbnailBackgroundColor: .white, separatorColor: .gray)
        surface.updatePresentation(showsThumbnails: false, footerHeight: 0,
            hidesNativePDF: false, thumbnailBackgroundColor: .white, separatorColor: .gray)
        window.layoutIfNeeded()
        surface.layoutIfNeeded()
        #expect(view.document === document && connection.documentIdentity == identity)
        #expect(!baseView.isFindInteractionEnabled)

        // Reuse the owned view for a different actual PDF and connection
        // generation; custom search remains available and targets that source.
        view.currentSelection = nil
        view.document = replacement
        connection.connect(view)
        session.configure(connection: connection)
        let newIdentity = try #require(connection.documentIdentity)
        #expect(newIdentity != identity)
        baseView.isFindInteractionEnabled = true
        let fresh = try await session.search(query: "REPLACEMENTNEEDLE", fingerprint: fingerprint,
            mode: .literal, page: 0, pageSize: 20)
        #expect(fresh.results.count == 1)
        #expect(fresh.results.first?.pdfTextTarget?.expectedText == "REPLACEMENTNEEDLE")
        #expect(view.document === replacement && connection.pdfView === view)
        #expect(!baseView.isFindInteractionEnabled && !replacement.isFinding)
        return PDFKitFixtureViewWitness(view)
    }
}
#endif
