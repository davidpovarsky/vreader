#if canImport(UIKit)
import Testing
import Foundation
import AVFoundation
@testable import vreader

@Suite("Readr narration callback isolation")
@MainActor
struct ReadrNarrationCallbackTests {
    @Test func staleProgressAndFinishCannotOverwriteNewUtterance() async throws {
        let mock = NarrationCallbackSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioSession: .immediateForTesting())
        service.startSpeaking(text: "Old source.")
        let old = try #require(mock.utterance)
        service.startSpeaking(text: "New source.")
        service.speechSynthesizer(mock.probe, willSpeakRangeOfSpeechString: NSRange(location: 7, length: 3),
            utterance: old)
        service.speechSynthesizer(mock.probe, didFinish: old)
        for _ in 0..<100 { await Task.yield() }
        #expect(service.state == .speaking)
        #expect(service.currentOffsetUTF16 == 0)
        #expect(service.currentSentence == "New source.")
        service.stop()
    }

    @Test func chapterSleepFinishesAtExactBoundaryAndResumeStartsNextChapter() async {
        let mock = NarrationCallbackSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioSession: .immediateForTesting())
        let text = "First. Second."
        service.startSpeaking(text: text, context: .init(documentOffsetUTF16: 0,
            chapters: [.init(title: "One", rangeUTF16: 0..<7),
                       .init(title: "Two", rangeUTF16: 7..<text.utf16.count)]))
        service.setSleepMode(.endOfChapter)
        mock.finish()
        for _ in 0..<100 where service.state != .paused { await Task.yield() }
        #expect(service.state == .paused)
        #expect(service.currentOffsetUTF16 == 7)
        #expect(service.sleepMode == .off)
        service.resume()
        #expect(service.state == .speaking)
        #expect(mock.utterance?.speechString == "Second.")
        #expect(service.documentCursorUTF16 == 7)
        service.stop()
    }

    @Test func configuredHTTPVoiceIsAuthoritativeAndUnsupportedRateIsNotAdvertised() {
        let config = HTTPTTSConfig(endpoint: "https://example.invalid/tts", apiKey: "test",
            voice: "configured-provider-voice")
        let service = TTSService(synthesizerFactory: { HTTPSpeechSynthesizer(config: config) }, audioSession: .immediateForTesting())
        #expect(!service.supportsRateControl)
        #expect(!service.supportsVoiceSelection)
        #expect(service.voiceName == "configured-provider-voice")
        service.selectVoice(identifier: service.availableNarrationVoices.first?.id)
        #expect(service.voiceName == "configured-provider-voice")
    }
}

private final class NarrationCallbackSynthesizer: SpeechSynthesizing {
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
        if active, let utterance { delegateTarget?.speechSynthesizer?(probe, didCancel: utterance) }
        return active
    }
    func finish() {
        isSpeaking = false; isPaused = false
        if let utterance { delegateTarget?.speechSynthesizer?(probe, didFinish: utterance) }
    }
}
#endif
