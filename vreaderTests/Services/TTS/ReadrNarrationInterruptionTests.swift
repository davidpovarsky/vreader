#if canImport(UIKit)
import AVFoundation
import Foundation
import Testing
@testable import vreader

@Suite("Readr narration audio interruptions")
@MainActor
struct ReadrNarrationInterruptionTests {
    @Test func systemRecommendedResumeRestoresOnlyInterruptedPlayback() {
        let center = NotificationCenter()
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioNotificationCenter: center, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.")
        service.simulateWillSpeakRange(location: 7, length: 6, fromOffset: 0)
        interrupt(center, type: .began)
        #expect(service.state == .paused)
        #expect(service.currentOffsetUTF16 == 7)
        interrupt(center, type: .ended, shouldResume: true)
        #expect(service.state == .speaking)
        #expect(mock.resumeCalled)
        #expect(service.currentOffsetUTF16 == 7)
    }

    @Test(arguments: ["pause", "stop", "replace"])
    func newerUserIntentWinsOverDelayedSystemResume(action: String) {
        let center = NotificationCenter()
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioNotificationCenter: center, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "Original source.")
        interrupt(center, type: .began)
        switch action {
        case "pause": service.pause()
        case "stop": service.stop()
        default: service.startSpeaking(text: "New source.")
        }
        interrupt(center, type: .ended, shouldResume: true)
        #expect(!mock.resumeCalled)
        #expect(service.state == (action == "pause" ? .paused : action == "stop" ? .idle : .speaking))
        if action == "replace" { #expect(service.currentSentence == "New source.") }
    }

    @Test(arguments: [false, true])
    func noResumeWithoutBothSystemRecommendationAndPreviouslyPlaying(wasPaused: Bool) {
        let center = NotificationCenter()
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioNotificationCenter: center, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "Source.")
        if wasPaused { service.pause() }
        interrupt(center, type: .began)
        interrupt(center, type: .ended, shouldResume: wasPaused)
        #expect(service.state == .paused)
        #expect(!mock.resumeCalled)
    }

    @Test func disconnectedOutputPausesAndDoesNotResumeOnAnotherRoute() {
        let center = NotificationCenter()
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioNotificationCenter: center, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "Private listening.")
        center.post(name: AVAudioSession.routeChangeNotification, object: nil,
            userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
        #expect(service.state == .paused)
        center.post(name: AVAudioSession.routeChangeNotification, object: nil,
            userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue])
        #expect(service.state == .paused)
    }

    private func interrupt(_ center: NotificationCenter, type: AVAudioSession.InterruptionType,
                           shouldResume: Bool = false) {
        center.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [
            AVAudioSessionInterruptionTypeKey: type.rawValue,
            AVAudioSessionInterruptionOptionKey: shouldResume ? AVAudioSession.InterruptionOptions.shouldResume.rawValue : 0
        ])
    }
}
#endif
