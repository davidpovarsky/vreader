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

    @Test func uninstalledVoiceCannotReplaceCurrentSelection() {
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        let initial = service.selectedVoiceIdentifier
        service.selectVoice(identifier: "invalid.uninstalled.voice")
        #expect(service.selectedVoiceIdentifier == initial)
    }
}
#endif
