#if canImport(UIKit)
import Foundation
import Testing
@testable import vreader

@Suite("Readr narration live provider lease")
@MainActor
struct ReadrNarrationSourceLeaseTests {
    @Test(arguments: [false, true])
    func detachedSourceStopsActiveOrPausedSpeech(paused: Bool) async throws {
        let fixture = SourceLeaseFixture()
        defer { fixture.service.stop() }
        fixture.start()
        await fixture.waitForLoad()
        #expect(fixture.service.state == .speaking)
        if paused { fixture.service.pause() }
        fixture.registry.detach(fixture.registration)
        #expect(fixture.service.state == .idle)
        #expect(!fixture.coordinator.isPreparing)
        #expect(fixture.coordinator.errorMessage == nil)
    }

    @Test func replacementProviderRevokesTheOldPlayback() async {
        let fixture = SourceLeaseFixture()
        defer { fixture.service.stop() }
        fixture.start()
        await fixture.waitForLoad()
        #expect(fixture.service.state == .speaking)
        fixture.registry.attach(fixture.replacement(), for: fixture.session)
        #expect(fixture.service.state == .idle)
    }

    @Test func anotherReaderOfTheSameBookCannotInterruptThisPlayback() async {
        let fixture = SourceLeaseFixture()
        defer { fixture.service.stop() }
        fixture.start()
        await fixture.waitForLoad()
        let otherSession = AIDocumentSessionID(fingerprintKey: fixture.session.fingerprintKey,
            readerToken: UUID())
        let other = fixture.registry.attach(fixture.replacement(), for: otherSession)
        fixture.registry.detach(other)
        #expect(fixture.service.state == .speaking)
        #expect(fixture.service.currentSentence == "Original source.")
    }

    @Test func staleDetachAfterRebindingCannotStopANewerSelection() async {
        let fixture = SourceLeaseFixture()
        defer { fixture.service.stop() }
        fixture.start()
        await fixture.waitForLoad()
        fixture.coordinator.cancel()
        let provider = fixture.replacement()
        let registration = fixture.registry.attach(provider, for: fixture.session)
        let retained = fixture.coordinator.retainSource(session: fixture.session,
            provider: provider, service: fixture.service)
        #expect(retained)
        fixture.service.startSpeaking(text: "New selected text.")
        fixture.registry.detach(fixture.registration)
        // A queued old notification is judged against the registry's current
        // identity, not its historical event kind.
        fixture.center.post(name: .aiDocumentRegistryDidChange,
            object: AIDocumentRegistryChange(session: fixture.session, kind: .detached))
        #expect(fixture.service.state == .speaking)
        #expect(fixture.service.currentSentence == "New selected text.")
        fixture.registry.detach(registration)
        #expect(fixture.service.state == .idle)
    }

    @Test func detachCancelsPreparationBeforeADelayedLoadReturns() async throws {
        let fixture = SourceLeaseFixture()
        defer { fixture.service.stop() }
        let probe = SourceLeaseLoadProbe()
        fixture.coordinator.start(service: fixture.service, isCurrent: { true },
            session: fixture.session, provider: fixture.provider) { await probe.load() }
        for _ in 0..<100 where probe.continuation == nil { await Task.yield() }
        #expect(probe.continuation != nil)
        fixture.registry.detach(fixture.registration)
        #expect(!fixture.coordinator.isPreparing)
        probe.complete()
        for _ in 0..<100 { await Task.yield() }
        #expect(fixture.service.state == .idle)
        #expect(fixture.coordinator.errorMessage == nil)
    }

    @Test(arguments: [false, true])
    func missingOrAlreadyReplacedProviderNeverBeginsExtraction(replaced: Bool) async {
        let fixture = SourceLeaseFixture()
        if replaced { fixture.registry.attach(fixture.replacement(), for: fixture.session) }
        else { fixture.registry.detach(fixture.registration) }
        var loaded = false
        fixture.coordinator.start(service: fixture.service, isCurrent: { true },
            session: fixture.session, provider: fixture.provider) {
            loaded = true
            return .init(text: "Stale source.", fromOffset: 0, context: .unlocated)
        }
        for _ in 0..<100 { await Task.yield() }
        #expect(!loaded)
        #expect(!fixture.coordinator.isPreparing)
        #expect(fixture.service.state == .idle)
        #expect(fixture.coordinator.errorMessage == ReadrNarrationSourceError.documentUnavailable.localizedDescription)
    }
}

@MainActor
private final class SourceLeaseFixture {
    let center: NotificationCenter
    let registry: AIDocumentProviderRegistry
    let coordinator: ReadrNarrationStartCoordinator
    let provider: AITXTDocumentProvider
    let session: AIDocumentSessionID
    let registration: AIDocumentRegistration
    let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())

    init() {
        let center = NotificationCenter()
        let registry = AIDocumentProviderRegistry(notificationCenter: center)
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "d", count: 64),
            fileByteCount: 50, format: .txt)
        let session = AIDocumentSessionID(fingerprintKey: fingerprint.canonicalKey, readerToken: UUID())
        let provider = AITXTDocumentProvider(fingerprint: fingerprint, text: "Original source. Next sentence.",
            currentLocator: Locator.validated(bookFingerprint: fingerprint, charOffsetUTF16: 0)!)
        self.center = center
        self.registry = registry
        self.session = session
        self.provider = provider
        self.registration = registry.attach(provider, for: session)
        self.coordinator = ReadrNarrationStartCoordinator(documentResolver: registry, notificationCenter: center)
    }

    func replacement() -> AITXTDocumentProvider {
        AITXTDocumentProvider(fingerprint: provider.bookFingerprint, text: "Replacement source.",
            currentLocator: Locator.validated(bookFingerprint: provider.bookFingerprint, charOffsetUTF16: 0)!)
    }

    func start() {
        coordinator.start(service: service, isCurrent: { true }, session: session, provider: provider) {
            .init(text: self.provider.exactText, fromOffset: 0, context: .unlocated)
        }
    }

    func waitForLoad() async {
        for _ in 0..<100 where coordinator.isPreparing { await Task.yield() }
    }
}

@MainActor
private final class SourceLeaseLoadProbe {
    var continuation: CheckedContinuation<ReadrNarrationSourcePlan, Never>?
    func load() async -> ReadrNarrationSourcePlan {
        await withCheckedContinuation { continuation = $0 }
    }
    func complete() {
        continuation?.resume(returning: .init(text: "Old delayed source.", fromOffset: 0, context: .unlocated))
        continuation = nil
    }
}
#endif
