#if canImport(UIKit)
import Foundation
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
