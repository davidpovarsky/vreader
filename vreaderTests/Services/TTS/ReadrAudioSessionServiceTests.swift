#if canImport(UIKit)
import AVFoundation
import Foundation
import Testing
@testable import vreader

@Suite("Narration waits for its owned audio session")
@MainActor
struct ReadrAudioSessionServiceTests {
    @Test func startDoesNotSpeakBeforeTheSessionIsReady() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        defer { service.stop() }
        service.startSpeaking(text: "Read from this position.", fromOffset: 5)
        #expect(service.state == .speaking)
        #expect(service.isPreparingSpeech)
        #expect(!mock.speakCalled)
        backend.complete()
        #expect(mock.lastUtteranceText == "from this position.")
    }

    @Test func stopDuringActivationCannotReviveTheReader() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        service.startSpeaking(text: "Must stay stopped.")
        service.stop()
        backend.complete()
        #expect(service.state == .idle)
        #expect(!mock.speakCalled)
        #expect(backend.operations == [true, false])
        backend.complete()
    }

    @Test func pausedPendingSpeechWaitsForExplicitResume() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.")
        service.pause()
        backend.complete()
        backend.complete()
        #expect(service.state == .paused)
        #expect(!mock.speakCalled)
        service.resume()
        #expect(!mock.speakCalled)
        backend.complete()
        #expect(service.state == .speaking)
        #expect(mock.lastUtteranceText == "First. Second.")
    }

    @Test func replacementBeforeActivationOnlySpeaksTheLatestText() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        defer { service.stop() }
        service.startSpeaking(text: "Obsolete source.")
        service.startSpeaking(text: "Current source.")
        backend.complete()
        #expect(mock.lastUtteranceText == "Current source.")
        #expect(backend.operations == [true])
        #expect(service.currentSentence == "Current source.")
    }

    @Test func resumeDoesNotOvertakePendingDeactivation() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        defer { service.stop() }
        service.startSpeaking(text: "A real paused utterance.")
        backend.complete()
        service.pause()
        service.resume()
        #expect(!mock.resumeCalled)
        backend.complete()
        #expect(!mock.resumeCalled)
        backend.complete()
        #expect(mock.resumeCalled)
        #expect(service.state == .speaking)
    }

    @Test func activationFailureIsVisibleAndCanBeRetried() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        defer { service.stop() }
        service.startSpeaking(text: "Retry the same source.")
        backend.complete(error: "Audio route unavailable")
        #expect(service.state == .paused)
        #expect(service.audioSessionError == "Audio route unavailable")
        #expect(!mock.speakCalled)
        service.resume()
        #expect(service.audioSessionError == nil)
        backend.complete()
        #expect(mock.lastUtteranceText == "Retry the same source.")
        #expect(service.state == .speaking)
    }

    @Test func pausingAgainDuringResumePreventsLateContinue() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        defer { service.stop() }
        service.startSpeaking(text: "Keep the newest pause intent.")
        backend.complete()
        service.pause()
        backend.complete()
        service.resume()
        service.pause()
        backend.complete()
        backend.complete()
        #expect(!mock.resumeCalled)
        #expect(service.state == .paused)
    }

    @Test func staleDeactivationErrorCannotReplaceANewerPlaybackState() {
        let backend = DeferredNarrationAudioBackend()
        let mock = MockSpeechSynthesizer()
        let service = makeService(mock, backend)
        defer { service.stop() }
        service.startSpeaking(text: "First.")
        backend.complete()
        service.pause()
        service.startSpeaking(text: "Second.")
        backend.complete(error: "Obsolete release error")
        #expect(service.audioSessionError == nil)
        backend.complete()
        #expect(service.state == .speaking)
        #expect(mock.lastUtteranceText == "Second.")
    }

    private func makeService(_ mock: MockSpeechSynthesizer,
                             _ backend: DeferredNarrationAudioBackend) -> TTSService {
        TTSService(synthesizerFactory: { mock },
            audioSession: ReadrAudioSessionCoordinator(backend: backend))
    }
}
#endif
