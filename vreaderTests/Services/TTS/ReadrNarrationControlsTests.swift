#if canImport(UIKit)
import Testing
import Foundation
@testable import vreader

@Suite("Readr narration controls")
@MainActor
struct ReadrNarrationControlsTests {
    @Test(arguments: [false, true])
    func sentenceSkipPreservesExactSourceAndPause(paused: Bool) {
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioSession: .immediateForTesting())
        let text = "First 🌍. Second שָׁלוֹם. Third."
        let offset = (text as NSString).range(of: "Second").location
        service.startSpeaking(text: text, context: .init(documentOffsetUTF16: 400))
        if paused { service.pause() }
        service.skipSentence(forward: true)
        #expect(service.currentOffsetUTF16 == offset)
        #expect(service.documentCursorUTF16 == 400 + offset)
        #expect(mock.lastUtteranceText == (text as NSString).substring(from: offset))
        #expect(service.state == (paused ? .paused : .speaking))
        service.skipSentence(forward: false)
        #expect(service.currentOffsetUTF16 == 0)
        #expect(mock.lastUtteranceText == text)
    }

    @Test func timedSleepPausesAtCursorAndNeverFiresAfterStop() {
        var now = Date(timeIntervalSince1970: 100)
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, now: { now }, audioSession: .immediateForTesting())
        service.startSpeaking(text: "First. Second.")
        service.simulateWillSpeakRange(location: 7, length: 6, fromOffset: 0)
        service.setSleepMode(.after(minutes: 5))
        now.addTimeInterval(300)
        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.currentOffsetUTF16 == 7)
        #expect(service.sleepMode == .off)
        service.stop()
        now.addTimeInterval(300)
        service.refreshSleepTimer()
        #expect(service.state == .idle)
        #expect(service.sleepRemaining == nil)
    }

    @Test func endOfChapterUsesRealBoundaryAndUnlocatedTextDoesNotInventOne() {
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioSession: .immediateForTesting())
        let text = "First. Second."
        service.startSpeaking(text: text, context: .init(documentOffsetUTF16: 0,
            chapters: [.init(title: "One", rangeUTF16: 0..<7),
                       .init(title: "Two", rangeUTF16: 7..<text.utf16.count)]))
        service.setSleepMode(.endOfChapter)
        #expect(mock.lastUtteranceText == "First. ")
        #expect(service.sleepMode == .endOfChapter)
        service.startSpeaking(text: "Selection", context: .unlocated)
        service.setSleepMode(.endOfChapter)
        #expect(service.sleepMode == .off)
        #expect(service.documentCursorUTF16 == nil)
        #expect(mock.lastUtteranceText == "Selection")
    }

    @Test(arguments: [false, true])
    func skippingBackCancelsSleepOnlyWhenLeavingChapter(paused: Bool) {
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioSession: .immediateForTesting())
        let text = "First. Second. Third. Fourth."
        let second = (text as NSString).range(of: "Second").location
        let third = (text as NSString).range(of: "Third").location
        let fourth = (text as NSString).range(of: "Fourth").location
        service.startSpeaking(text: text, context: .init(documentOffsetUTF16: 0,
            chapters: [.init(title: "One", rangeUTF16: 0..<second),
                       .init(title: "Two", rangeUTF16: second..<fourth),
                       .init(title: "Three", rangeUTF16: fourth..<text.utf16.count)]))
        service.simulateWillSpeakRange(location: third, length: 5, fromOffset: 0)
        if paused { service.pause() }
        service.setSleepMode(.endOfChapter)
        service.skipSentence(forward: false)
        #expect(service.currentOffsetUTF16 == second)
        #expect(service.sleepMode == .endOfChapter)
        #expect(mock.lastUtteranceText == "Second. Third. ")
        service.skipSentence(forward: false)
        #expect(service.currentOffsetUTF16 == 0)
        #expect(service.sleepMode == .off)
        #expect(mock.lastUtteranceText == text)
        #expect(service.state == (paused ? .paused : .speaking))
    }

    @Test func voiceInventoryIsDeferredUntilTheListenMenuNeedsIt() {
        let prefs = UserDefaults(suiteName: UUID().uuidString)!
        prefs.set("offline.voice", forKey: ReadrNarrationController.voiceKey)
        defer { prefs.removeObject(forKey: ReadrNarrationController.voiceKey) }
        let controller = ReadrNarrationController(
            isHTTP: false, httpVoice: nil, preferences: prefs, now: { Date() })
        #expect(controller.voices == nil)
        #expect(controller.selectedVoiceIdentifier == "offline.voice")
        #expect(controller.voiceName == "Loading voice…")
        controller.selectVoice(identifier: nil)
        #expect(controller.voiceName == "System default")
        #expect(prefs.string(forKey: ReadrNarrationController.voiceKey) == nil)
        let remote = ReadrNarrationController(
            isHTTP: true, httpVoice: "Remote", preferences: nil, now: { Date() })
        remote.refreshVoices()
        #expect(remote.voices == nil)
        #expect(remote.voiceName == "Remote")
    }

    @Test func uninstalledVoiceCannotReplaceCurrentSelection() {
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        let initial = service.selectedVoiceIdentifier
        service.selectVoice(identifier: "invalid.uninstalled.voice")
        #expect(service.selectedVoiceIdentifier == initial)
    }

    @Test func timedSleepArmedWhilePausedWaitsForPlayback() {
        var now = Date(timeIntervalSince1970: 100)
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, now: { now },
                                 audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.")
        service.simulateWillSpeakRange(location: 0, length: 5, fromOffset: 0)
        service.pause()
        service.setSleepMode(.after(minutes: 1))

        now.addTimeInterval(120)
        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.sleepMode == .after(minutes: 1))
        #expect(service.sleepRemaining == 60)

        service.resume()
        now.addTimeInterval(59)
        service.refreshSleepTimer()
        #expect(service.state == .speaking)
        #expect(service.sleepRemaining == 1)
        now.addTimeInterval(1)
        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.sleepMode == .off)
    }

    @Test func timedSleepPreservesRemainderAcrossPauseWithoutATimerTick() {
        var now = Date(timeIntervalSince1970: 100)
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() },
                                 now: { now }, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.")
        service.simulateWillSpeakRange(location: 7, length: 6, fromOffset: 0)
        service.setSleepMode(.after(minutes: 1))

        // No explicit timer refresh before pause: the real playback transition
        // must capture the elapsed twenty seconds itself.
        now.addTimeInterval(20)
        service.pause()
        #expect(service.sleepRemaining == 40)
        now.addTimeInterval(600)
        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.sleepMode == .after(minutes: 1))
        #expect(service.sleepRemaining == 40)

        service.resume()
        now.addTimeInterval(39)
        service.refreshSleepTimer()
        #expect(service.state == .speaking)
        #expect(service.sleepRemaining == 1)
        now.addTimeInterval(1)
        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.currentOffsetUTF16 == 7)
        #expect(service.sleepMode == .off)
    }

    @Test func timedSleepWaitsForInitialSpeechProgress() {
        var now = Date(timeIntervalSince1970: 100)
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() },
                                 now: { now }, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.")
        #expect(service.isPreparingSpeech)
        service.setSleepMode(.after(minutes: 1))

        now.addTimeInterval(120)
        service.refreshSleepTimer()
        #expect(service.state == .speaking)
        #expect(service.isPreparingSpeech)
        #expect(service.sleepMode == .after(minutes: 1))
        #expect(service.sleepRemaining == 60)

        service.simulateWillSpeakRange(location: 0, length: 5, fromOffset: 0)
        #expect(!service.isPreparingSpeech)
        now.addTimeInterval(59)
        service.refreshSleepTimer()
        #expect(service.state == .speaking)
        #expect(service.sleepRemaining == 1)
        now.addTimeInterval(1)
        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.sleepMode == .off)
    }

    @Test func timedSleepRetainsRemainderDuringRateRestartWithoutExtendingDeadline() {
        var now = Date(timeIntervalSince1970: 100)
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() },
                                 now: { now }, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.")
        service.simulateWillSpeakRange(location: 7, length: 6, fromOffset: 0)
        service.setSleepMode(.after(minutes: 1))

        now.addTimeInterval(10)
        service.rate = 0.6
        #expect(service.isPreparingSpeech)
        #expect(service.currentOffsetUTF16 == 7)
        #expect(service.sleepRemaining == 50)
        now.addTimeInterval(120)
        service.refreshSleepTimer()
        #expect(service.state == .speaking)
        #expect(service.sleepRemaining == 50)

        service.simulateWillSpeakRange(location: 0, length: 1, fromOffset: 7)
        now.addTimeInterval(10)
        service.simulateWillSpeakRange(location: 1, length: 1, fromOffset: 7)
        #expect(service.sleepRemaining == 40)
        now.addTimeInterval(10)
        service.simulateWillSpeakRange(location: 2, length: 1, fromOffset: 7)
        #expect(service.sleepRemaining == 30)
        now.addTimeInterval(30)
        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.currentOffsetUTF16 == 9)
        #expect(service.sleepMode == .off)
    }


    @Test func expiredSleepDuringRateRestartWaitsForExplicitExpiryRefresh() {
        var now = Date(timeIntervalSince1970: 100)
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, now: { now },
                                 audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: "First. Second.")
        service.simulateWillSpeakRange(location: 7, length: 6, fromOffset: 0)
        service.setSleepMode(.after(minutes: 1))

        // Expiry is not evaluated before restarting. Synchronizing the clock
        // inside enqueue must remain passive until audio activation returns.
        now.addTimeInterval(60)
        service.rate = 0.6
        #expect(service.state == .speaking)
        #expect(service.isPreparingSpeech)
        #expect(service.sleepRemaining == 0)
        #expect(service.sleepMode == .after(minutes: 1))
        #expect(!mock.pauseCalled)
        #expect(mock.lastUtteranceRate == 0.6)

        service.refreshSleepTimer()
        #expect(service.state == .paused)
        #expect(service.sleepMode == .off)
        #expect(service.sleepRemaining == nil)
        #expect(service.currentOffsetUTF16 == 7)
        #expect(mock.pauseCalled)
    }

}
#endif
