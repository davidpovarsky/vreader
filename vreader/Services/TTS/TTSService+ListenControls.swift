#if canImport(UIKit)
import Foundation

extension TTSService {
    var sourceContext: ReadrNarrationSourceContext { narration.cursor?.context ?? .unlocated }
    var documentCursorUTF16: Int? { narration.cursor?.documentOffset(local: currentOffsetUTF16) }
    var narrationNavigationLocator: Locator? { narration.navigationLocator }
    var currentSentence: String { narration.currentSentence }
    var currentChapterTitle: String? { narration.chapter?.title }
    var narrationProgress: Double { narration.progress }
    var canSkipForward: Bool { narration.adjacentSentenceOffset(forward: true) != nil }
    var canSkipBackward: Bool { narration.adjacentSentenceOffset(forward: false) != nil }
    var supportsRateControl: Bool { narration.supportsRateControl }
    var supportsVoiceSelection: Bool { narration.supportsVoiceSelection }
    var availableNarrationVoices: [ReadrNarrationVoice] { narration.voices ?? [] }
    var hasLoadedNarrationVoices: Bool { narration.voices != nil }
    var selectedVoiceIdentifier: String? { narration.selectedVoiceIdentifier }
    var voiceName: String { narration.voiceName }
    var sleepMode: ReadrNarrationSleepMode { narration.sleepMode }
    var sleepRemaining: TimeInterval? { narration.sleepRemaining }
    var canSleepAtChapterEnd: Bool { narration.chapter != nil }

    func skipSentence(forward: Bool) { narration.skipSentence(forward: forward) }
    func setSleepMode(_ mode: ReadrNarrationSleepMode) { narration.setSleepMode(mode) }
    func refreshSleepTimer() { narration.refreshSleepTimer() }
    func selectVoice(identifier: String?) { narration.selectVoice(identifier: identifier) }
    func refreshNarrationVoices() { narration.refreshVoices() }
}
#endif
