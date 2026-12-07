#if canImport(UIKit)
import AVFoundation
import Foundation
import Testing
@testable import vreader

@Suite("Readr narration cancellation ordering")
@MainActor
struct ReadrNarrationCancellationTests {
    @Test func activeFailureBeforeDelayedOldCancellationCannotLeaveSpeechStuck() async throws {
        let mock = DeferredCancellationSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "Same words.")
        let old = try #require(mock.utterance)
        service.startSpeaking(text: "Same words.")
        let current = try #require(mock.utterance)
        service.speechSynthesizer(mock.probe, didCancel: current)
        for _ in 0..<100 where service.state != .idle { await Task.yield() }
        #expect(service.state == .idle, "The active failure must not be consumed as an old restart cancellation")
        service.startSpeaking(text: "Third source.")
        service.speechSynthesizer(mock.probe, didCancel: old)
        for _ in 0..<100 { await Task.yield() }
        #expect(service.state == .speaking, "A late old cancellation must not stop a newer source")
        #expect(service.currentOffsetUTF16 == 0)
    }
}

private final class DeferredCancellationSynthesizer: SpeechSynthesizing {
    let probe = AVSpeechSynthesizer()
    weak var delegateTarget: AVSpeechSynthesizerDelegate?
    var isSpeaking = false
    var isPaused = false
    private(set) var utterance: AVSpeechUtterance?
    func speak(_ value: SpeechUtteranceProtocol) {
        utterance = value as? AVSpeechUtterance
        isSpeaking = true; isPaused = false
    }
    func pauseSpeaking() -> Bool { isSpeaking = false; isPaused = true; return true }
    func continueSpeaking() -> Bool { isSpeaking = true; isPaused = false; return true }
    func stopSpeaking() -> Bool {
        let active = isSpeaking || isPaused
        isSpeaking = false; isPaused = false
        return active // Test deliberately controls the callback delivery order.
    }
}
#endif
