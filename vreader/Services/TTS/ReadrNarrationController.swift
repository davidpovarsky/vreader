#if canImport(UIKit)
import Foundation
import AVFoundation
import Observation

struct ReadrNarrationVoice: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let language: String
}

/// UI adaptation over the existing speech service, retaining its provider.
@MainActor @Observable
final class ReadrNarrationController {
    @ObservationIgnored weak var service: TTSService?
    private(set) var cursor: ReadrNarrationCursor?
    private(set) var sleepMode: ReadrNarrationSleepMode = .off
    private(set) var sleepRemaining: TimeInterval?
    private(set) var sleepBoundaryUTF16: Int?
    private(set) var selectedVoiceIdentifier: String?
    private(set) var voices: [ReadrNarrationVoice]?
    let supportsRateControl: Bool
    let supportsVoiceSelection: Bool
    let configuredHTTPVoice: String?
    private let preferences: UserDefaults?
    private let now: () -> Date
    private var sleepDeadline: Date?
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    @ObservationIgnored private var navigationKey: ReadrNarrationNavigationKey?
    @ObservationIgnored private var cachedNavigationLocator: Locator?

    static let rateKey = "readrNarrationRate"
    static let voiceKey = "readrNarrationVoice"

    init(isHTTP: Bool, httpVoice: String?, preferences: UserDefaults?, now: @escaping () -> Date) {
        supportsRateControl = !isHTTP
        supportsVoiceSelection = !isHTTP
        configuredHTTPVoice = httpVoice
        self.preferences = preferences
        self.now = now
        selectedVoiceIdentifier = preferences?.string(forKey: Self.voiceKey)
    }

    var restoredRate: Float? {
        (preferences?.object(forKey: Self.rateKey) as? NSNumber)?.floatValue
    }
    var voiceName: String {
        if let configuredHTTPVoice { return configuredHTTPVoice }
        guard let selectedVoiceIdentifier else { return String(localized: "System default") }
        return voices?.first { $0.id == selectedVoiceIdentifier }?.name ?? String(localized: "Loading voice…")
    }
    var currentSentence: String { cursor?.sentence(at: service?.currentOffsetUTF16 ?? 0) ?? "" }
    var progress: Double { cursor?.progress(at: service?.currentOffsetUTF16 ?? 0) ?? 0 }
    var chapter: ReadrNarrationChapter? { cursor?.chapter(at: service?.currentOffsetUTF16 ?? 0) }
    var navigationLocator: Locator? {
        guard let cursor, let service, let key = cursor.navigationKey(at: service.currentOffsetUTF16) else { return nil }
        if navigationKey != key {
            navigationKey = key
            cachedNavigationLocator = cursor.navigationLocator(at: service.currentOffsetUTF16)
        }
        return cachedNavigationLocator
    }

    func configure(text: String, context: ReadrNarrationSourceContext) {
        clearSleep()
        navigationKey = nil
        cachedNavigationLocator = nil
        // A new play request owns its literal source. Canonically equivalent
        // Swift strings may have different UTF16 ranges. Rate/voice/skip
        // restarts reuse the retained cursor and do not call configure.
        cursor = ReadrNarrationCursor(text: text, context: context)
    }

    func storeRate(_ rate: Float) { preferences?.set(rate, forKey: Self.rateKey) }

    @ObservationIgnored private var loadingVoices = false

    func refreshVoices() {
        guard supportsVoiceSelection, !loadingVoices else { return }
        loadingVoices = true
        // Speech inventory may block waiting for system assets. Load only when
        // the voice picker appears, outside the main actor and cooperative pool.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let snapshot = AVSpeechSynthesisVoice.speechVoices().map {
                ReadrNarrationVoice(id: $0.identifier, name: $0.name, language: $0.language)
            }.sorted { ($0.language, $0.name, $0.id) < ($1.language, $1.name, $1.id) }
            DispatchQueue.main.async { [weak self] in
                self?.applyVoiceInventory(snapshot)
            }
        }
    }

    private func applyVoiceInventory(_ snapshot: [ReadrNarrationVoice]) {
        loadingVoices = false
        if let selectedVoiceIdentifier, !snapshot.contains(where: { $0.id == selectedVoiceIdentifier }) {
            self.selectedVoiceIdentifier = nil
        }
        voices = snapshot
    }

    func selectVoice(identifier: String?) {
        guard supportsVoiceSelection else { return }
        if let identifier, voices?.contains(where: { $0.id == identifier }) != true { return }
        guard selectedVoiceIdentifier != identifier else { return }
        selectedVoiceIdentifier = identifier
        if let identifier { preferences?.set(identifier, forKey: Self.voiceKey) }
        else { preferences?.removeObject(forKey: Self.voiceKey) }
        service?.restartNarrationAtCursor()
    }

    func adjacentSentenceOffset(forward: Bool) -> Int? {
        guard let service, service.state != .idle else { return nil }
        return cursor?.adjacentSentenceOffset(from: service.currentOffsetUTF16, forward: forward)
    }

    func skipSentence(forward: Bool) {
        guard let offset = adjacentSentenceOffset(forward: forward) else { return }
        // Skipping out of a chapter cancels that chapter's sleep boundary.
        if let boundary = sleepBoundaryUTF16,
           cursor?.chapter(at: offset)?.rangeUTF16.upperBound != boundary {
            clearSleep()
        }
        service?.restartNarration(fromOffset: offset)
    }

    func setSleepMode(_ mode: ReadrNarrationSleepMode) {
        guard let service, service.state != .idle else { return }
        if case .after(let minutes) = mode, !(1...1440).contains(minutes) { return }
        if mode == .endOfChapter, chapter == nil { return }
        let previousBoundary = sleepBoundaryUTF16
        clearSleep()
        switch mode {
        case .off: break
        case .after(let minutes):
            sleepMode = mode
            sleepRemaining = Double(minutes) * 60
            refreshSleepTimer()
            sleepTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    guard let self else { return }
                    self.refreshSleepTimer()
                }
            }
        case .endOfChapter:
            guard let chapter, chapter.rangeUTF16.upperBound > service.currentOffsetUTF16 else { return }
            sleepMode = mode
            sleepBoundaryUTF16 = chapter.rangeUTF16.upperBound
        }
        if previousBoundary != sleepBoundaryUTF16 { service.restartNarrationAtCursor() }
    }

    /// Capture elapsed playback before freezing or restarting the sleep clock.
    /// Expiry stays in refreshSleepTimer so a rate/voice restart cannot pause
    /// reentrantly while the replacement utterance is being enqueued.
    func synchronizeSleepClock() {
        guard case .after = sleepMode, let service else { return }
        let instant = now()
        if let deadline = sleepDeadline {
            sleepRemaining = max(0, deadline.timeIntervalSince(instant))
        }
        if service.state == .speaking && !service.isPreparingSpeech {
            if sleepDeadline == nil, let remaining = sleepRemaining {
                sleepDeadline = instant.addingTimeInterval(remaining)
            }
        } else {
            sleepDeadline = nil
        }
    }

    func refreshSleepTimer() {
        synchronizeSleepClock()
        if sleepRemaining == 0 {
            clearSleep()
            service?.pause()
        }
    }

    func consumeChapterBoundary(_ offset: Int) -> Bool {
        guard sleepBoundaryUTF16 == offset, let cursor, offset < cursor.lengthUTF16 else { return false }
        clearSleep()
        return true
    }

    func stop() {
        clearSleep()
        cursor = nil
        navigationKey = nil
        cachedNavigationLocator = nil
    }

    private func clearSleep() {
        sleepTask?.cancel()
        sleepTask = nil
        sleepMode = .off
        sleepDeadline = nil
        sleepBoundaryUTF16 = nil
        sleepRemaining = nil
    }
}
#endif
