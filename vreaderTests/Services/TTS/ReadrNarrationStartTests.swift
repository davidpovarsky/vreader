#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
@testable import vreader

@Suite("Readr narration source-load lifetime")
@MainActor
struct ReadrNarrationStartTests {
    @Test(arguments: [false, true])
    func canceledOrSupersededSourceLoadCannotReplaceASelection(cancel: Bool) async {
        let coordinator = ReadrNarrationStartCoordinator()
        let probe = NarrationLoadProbe()
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        defer { service.stop() }
        coordinator.start(service: service, isCurrent: { true }) { await probe.load() }
        for _ in 0..<100 where probe.continuation == nil { await Task.yield() }
        if cancel { coordinator.cancel() }
        service.startSpeaking(text: "New selected text.")
        probe.complete()
        for _ in 0..<100 { await Task.yield() }
        #expect(service.currentSentence == "New selected text.")
        #expect(!coordinator.isPreparing)
        #expect(coordinator.errorMessage == nil)
    }

    @Test("Listen tapped while the book opens waits for it, and a cancel drops the tap", arguments: [false, true])
    func listenWaitsForAnOpeningBook(cancel: Bool) async throws {
        let coordinator = ReadrNarrationStartCoordinator()
        var ready = false
        var begun = 0
        coordinator.startWhenReady(every: .milliseconds(1), isReady: { ready }, begin: { begun += 1 })
        #expect(coordinator.isPreparing)
        #expect(begun == 0)
        if cancel { coordinator.cancel() }
        ready = true
        for _ in 0..<200 where begun == 0 { try await Task.sleep(for: .milliseconds(1)) }
        #expect(begun == (cancel ? 0 : 1))
        #expect(!coordinator.isPreparing)
        #expect(coordinator.errorMessage == nil)
    }

    @Test func detachedProviderCannotStartAfterItsTextFinishesLoading() async {
        let coordinator = ReadrNarrationStartCoordinator()
        let probe = NarrationLoadProbe()
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        var attached = true
        coordinator.start(service: service, isCurrent: { attached }) { await probe.load() }
        for _ in 0..<100 where probe.continuation == nil { await Task.yield() }
        attached = false
        probe.complete()
        for _ in 0..<100 { await Task.yield() }
        #expect(service.state == .idle)
        #expect(!coordinator.isPreparing)
        #expect(coordinator.errorMessage == nil)
    }

    @Test(arguments: [false, true])
    func unresolvedOwnedPDFListenSupersedesPendingSource(staleDocument: Bool) async throws {
        try await withAsyncPDFKitTestViews { views in
            let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "d", count: 64),
                fileByteCount: 100, format: .pdf)
            let book = LibraryBookItem(fingerprintKey: fingerprint.canonicalKey, title: "PDF",
                author: nil, coverImagePath: nil, format: "pdf", fileByteCount: 100,
                addedAt: .distantPast, lastOpenedAt: nil, isFavorite: false,
                totalReadingSeconds: 0, averagePagesPerHour: nil, averageWordsPerMinute: nil)
            let document = try ReadrPDFSelectionFixture.document(texts: ["Current source."])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            let target = try #require(source.target(for: (source.text as NSString).range(of: "Current")))
            let coordinator = ReadrNarrationStartCoordinator()
            let probe = NarrationLoadProbe()
            let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() },
                audioSession: .immediateForTesting())
            defer {
                coordinator.cancel()
                probe.complete()
                service.stop()
                connection.disconnect(view)
            }
            // Initialize the existing state inputs; do not render or invoke a new engine.
            let reader = ReaderContainerView(book: book, readerPresentationIsMounted: true,
                pdfConnection: connection, ttsService: service, narrationStart: coordinator)
            coordinator.start(service: service, isCurrent: { true }) { await probe.load() }
            for _ in 0..<100 where probe.continuation == nil { await Task.yield() }
            try #require(probe.continuation != nil)
            #expect(coordinator.isPreparing)

            // Another book cannot supersede this reader's pending intent.
            reader.listenFromPDFPosition(Notification(name: .readerPDFListenFromHereResolved,
                object: nil, userInfo: ["fingerprintKey": "another-book"]))
            #expect(coordinator.isPreparing)
            #expect(coordinator.errorMessage == nil)

            // Missing target and stale document identity both fail before provider lookup.
            reader.listenFromPDFPosition(Notification(name: .readerPDFListenFromHereResolved,
                object: staleDocument ? target : nil,
                userInfo: ["fingerprintKey": fingerprint.canonicalKey, "pdfDocumentIdentity": UUID()]))
            #expect(!coordinator.isPreparing)
            #expect(service.state == .idle)
            #expect(coordinator.errorMessage == ReadrNarrationSourceError.pdfSelectionPositionUnavailable.errorDescription)
            probe.complete()
            for _ in 0..<100 { await Task.yield() }
            #expect(service.state == .idle)
            #expect(!coordinator.isPreparing)
            #expect(coordinator.errorMessage == ReadrNarrationSourceError.pdfSelectionPositionUnavailable.errorDescription)
        }
    }

    @Test func noSelectableTextIsVisibleAndNeverStartsSpeech() async {
        let coordinator = ReadrNarrationStartCoordinator()
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        coordinator.start(service: service, isCurrent: { true }) { throw ReadrNarrationSourceError.noSelectableText }
        for _ in 0..<100 where coordinator.isPreparing { await Task.yield() }
        #expect(service.state == .idle)
        #expect(coordinator.errorMessage == ReadrNarrationSourceError.noSelectableText.errorDescription)
    }
}

@MainActor
private final class NarrationLoadProbe {
    var continuation: CheckedContinuation<ReadrNarrationSourcePlan, Never>?
    func load() async -> ReadrNarrationSourcePlan {
        await withCheckedContinuation { continuation = $0 }
    }
    func complete() {
        continuation?.resume(returning: .init(text: "Old pending source.", fromOffset: 0, context: .unlocated))
        continuation = nil
    }
}
#endif
