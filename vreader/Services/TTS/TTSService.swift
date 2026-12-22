// Purpose: Manages text-to-speech playback using AVSpeechSynthesizer (or mock).
// Tracks state (idle/speaking/paused), current reading position (UTF-16 offset),
// and speech rate. Provides static helper to extract text from ReflowableTextSource.
//
// Key decisions:
// - @MainActor @Observable for SwiftUI data binding.
// - SpeechSynthesizing protocol injection for testability (no real audio in tests).
// - Rate clamped to 0.0...1.0 (AVSpeechUtterance valid range).
// - Empty/whitespace-only text is a no-op (stays idle).
// - Negative fromOffset clamped to 0; offset beyond text length is a no-op.
// - Position tracking via simulateWillSpeakRange (called by delegate in production).
//
// @coordinates-with: SpeechSynthesizing.swift, TTSControlBar.swift,
//   ReaderContainerView.swift, ReflowableTextSource.swift

import AVFoundation
import Foundation

@MainActor @Observable
final class TTSService: NSObject {

    // MARK: - State

    enum State: Sendable, Equatable {
        case idle
        case speaking
        case paused
    }

    private(set) var state: State = .idle
    /// The last narration that reached the end of its text by itself, not stopped.
    private(set) var lastNaturalEnd: ReadrNarrationEnd?
    private(set) var currentOffsetUTF16: Int = 0
    private(set) var hasStartedSpeech = false
    private(set) var audioSessionError: String?
    var isPreparingSpeech: Bool { state == .speaking && !hasStartedSpeech }
    let narration: ReadrNarrationController
    private let playbackSession: ReadrNarrationPlaybackSession
    private(set) var playbackIntentRevision: UInt64 = 0

    /// Speech rate in AVSpeechUtterance range (0.0–1.0). Clamped on set.
    ///
    /// Bug #226 / GH #910: this is a computed `get`/`set` over `_rate`, NOT a
    /// stored property with a clamping `didSet`. Under the `@Observable` macro
    /// a `didSet` that re-assigns its own property recurses unboundedly (the
    /// macro rewrites the property into a computed accessor over a backing
    /// store, so the `didSet`'s self-assignment re-enters the synthesized
    /// setter) → stack overflow. The `get`/`set` form clamps in `set` with no
    /// observer re-entry — same pattern as `ReaderSettingsStore.backgroundOpacity`
    /// and the Bug #222 fix for `ReaderSettingsStore.autoPageTurnInterval`.
    var rate: Float {
        get { _rate }
        set {
            let next = newValue.isFinite ? min(max(newValue, 0), 1) : 0.5
            guard next != _rate else { return }
            _rate = next
            narration.storeRate(next)
            if narration.supportsRateControl { restartNarrationAtCursor() }
        }
    }
    private var _rate: Float = 0.5

    // MARK: - Private

    private let synthesizer: SpeechSynthesizing
    private let audioSession: ReadrAudioSessionCoordinator
    private let audioOwner = UUID()
    private var audioRequestRevision: UInt64 = 0
    private var baseOffsetUTF16: Int = 0
    private var activeUtteranceID: ObjectIdentifier?
    private var utteranceEndUTF16 = 0
    /// Generation counter to prevent stale didCancel callbacks from clearing state
    /// during a stop→restart sequence. Incremented on each startSpeaking() call.
    private(set) var currentGeneration: Int = 0

    // MARK: - Init

    /// Creates a TTSService with a synthesizer factory for dependency injection.
    /// In production, pass `{ SystemSpeechSynthesizer() }` (or accept the default).
    /// In tests, pass `{ MockSpeechSynthesizer() }`.
    ///
    /// The default factory routes through `Self.defaultSynthesizer()` which
    /// returns `XCUITestMockSpeechSynthesizer()` when DEBUG-only
    /// `TTSTestOverride.useMockSynthesizer` is true (feature #45 WI-4e),
    /// otherwise the real `SystemSpeechSynthesizer`.
    init(
        synthesizerFactory: (() -> SpeechSynthesizing)? = nil,
        preferences: UserDefaults? = nil, now: @escaping () -> Date = Date.init,
        enableRemoteControls: Bool = false,
        remoteCoordinator: ReadrNarrationRemoteCoordinator? = nil,
        audioNotificationCenter: NotificationCenter = .default,
        audioSession: ReadrAudioSessionCoordinator? = nil
    ) {
        let factory = synthesizerFactory ?? { TTSService.defaultSynthesizer() }
        self.synthesizer = factory()
        self.audioSession = audioSession ?? .shared
        let http = synthesizer as? HTTPSpeechSynthesizer
        narration = ReadrNarrationController(isHTTP: http != nil,
            httpVoice: http?.configuredVoiceIdentifier, preferences: preferences, now: now)
        playbackSession = ReadrNarrationPlaybackSession(
            remote: enableRemoteControls ? (remoteCoordinator ?? .shared) : nil,
            notificationCenter: audioNotificationCenter)
        super.init()
        narration.service = self
        playbackSession.service = self
        if let saved = narration.restoredRate, saved.isFinite { _rate = min(max(saved, 0), 1) }

        // Feature #72 WI-0: wire the delegate generically via the protocol's
        // `delegateTarget` — works for ANY `SpeechSynthesizing` (on-device,
        // XCUITest mock, and the forthcoming HTTPSpeechSynthesizer adapter)
        // without type-casing. Previously only `SystemSpeechSynthesizer` /
        // `XCUITestMockSpeechSynthesizer` were special-cased, so a new adapter
        // would silently receive no callbacks.
        synthesizer.delegateTarget = self
    }

    deinit {
        let session = audioSession
        let owner = audioOwner
        Task { @MainActor in session.deactivate(owner: owner) }
    }

    /// Default synthesizer picker. Returns the XCUITest mock when the
    /// DEBUG-only override is active; otherwise the HTTP cloud-TTS adapter when
    /// a valid `HTTPTTSConfig` is configured (Feature #72); otherwise the
    /// on-device synthesizer. `configStore` is injectable for tests.
    @MainActor
    static func defaultSynthesizer(
        configStore: HTTPTTSConfigStore = HTTPTTSConfigStore()
    ) -> SpeechSynthesizing {
        #if DEBUG
        if TTSTestOverride.useMockSynthesizer {
            return XCUITestMockSpeechSynthesizer()
        }
        #endif
        // Feature #72: a configured + valid cloud provider takes over read-aloud.
        if let config = configStore.loadValidConfig() {
            return HTTPSpeechSynthesizer(config: config)
        }
        return SystemSpeechSynthesizer()
    }

    // MARK: - Public API

    /// Starts speaking the given text from the specified UTF-16 offset.
    /// Empty or whitespace-only text is a no-op. Negative offset clamped to 0.
    /// Offset beyond text length is a no-op.
    /// If the offset lands inside a surrogate pair, it is aligned forward to the
    /// next valid character boundary to prevent crashes.
    func startSpeaking(text: String, fromOffset: Int = 0,
                       context: ReadrNarrationSourceContext = .unlocated) {
        guard let safeOffset = Self.validSpeechOffset(in: text, requested: fromOffset) else { return }
        playbackIntentRevision &+= 1
        narration.configure(text: text, context: context)
        enqueueSpeech(text: text, fromOffset: safeOffset, reclaimRemote: true)
    }

    func restartNarrationAtCursor() { restartNarration(fromOffset: currentOffsetUTF16) }

    func restartNarration(fromOffset: Int) {
        guard state != .idle, let cursor = narration.cursor else { return }
        let wasPaused = state == .paused
        enqueueSpeech(text: cursor.text, fromOffset: fromOffset, reclaimRemote: false)
        if wasPaused { pause() }
    }

    private func enqueueSpeech(text: String, fromOffset: Int, reclaimRemote: Bool) {
        guard let safeOffset = Self.validSpeechOffset(in: text, requested: fromOffset) else { return }
        let utf16Count = text.utf16.count
        let utf16View = text.utf16
        let startIndex = utf16View.index(utf16View.startIndex, offsetBy: safeOffset)
        let endOffset = min(narration.sleepBoundaryUTF16 ?? utf16Count, utf16Count)
        guard endOffset > safeOffset else { return }
        let endIndex = utf16View.index(utf16View.startIndex, offsetBy: endOffset)
        guard let substring = String(utf16View[startIndex..<endIndex]), !substring.isEmpty else { return }
        guard playbackSession.prepareForPlayback(reclaim: reclaimRemote) else { return }

        // Increment generation to invalidate any pending didCancel from old utterance
        currentGeneration += 1

        // Invalidate the outgoing identity before stopping it. Active failures
        // and delayed old cancellations may arrive in either order.
        activeUtteranceID = nil
        synthesizer.stopSpeaking()

        baseOffsetUTF16 = safeOffset
        currentOffsetUTF16 = safeOffset

        // Create utterance
        let utterance = AVSpeechUtterance(string: substring)
        utterance.rate = rate
        if narration.supportsVoiceSelection, let identifier = narration.selectedVoiceIdentifier {
            utterance.voice = AVSpeechSynthesisVoice(identifier: identifier)
        }
        activeUtteranceID = ObjectIdentifier(utterance)
        utteranceEndUTF16 = endOffset
        hasStartedSpeech = false
        state = .speaking
        playbackSession.didChange()
        activateAudioSession { [weak self] in self?.synthesizer.speak(utterance) }
    }

    /// Pauses speech. No-op if not currently speaking.
    func pause() {
        playbackIntentRevision &+= 1
        guard state == .speaking else { return }
        synthesizer.pauseSpeaking()
        state = .paused
        deactivateAudioSession()
        playbackSession.didChange()
    }

    /// Resumes paused speech. No-op if not currently paused.
    func resume() {
        playbackIntentRevision &+= 1
        guard state == .paused else { return }
        if synthesizer.isPaused {
            guard playbackSession.prepareForPlayback(reclaim: true) else { return }
            state = .speaking
            playbackSession.didChange()
            activateAudioSession { [weak self] in self?.synthesizer.continueSpeaking() }
        } else if let cursor = narration.cursor {
            // End-of-chapter sleep finished its bounded utterance. Resume from
            // the retained next-chapter cursor instead of resuming dead audio.
            enqueueSpeech(text: cursor.text, fromOffset: currentOffsetUTF16, reclaimRemote: true)
        }
    }

    /// Stops speech and returns to idle. No-op if already idle.
    func stop() {
        playbackIntentRevision &+= 1
        narration.stop()
        let wasActive = state != .idle
        activeUtteranceID = nil
        state = .idle
        if wasActive { synthesizer.stopSpeaking() }
        currentOffsetUTF16 = 0
        baseOffsetUTF16 = 0
        if wasActive { deactivateAudioSession() }
        playbackSession.didChange()
    }

    // MARK: - Position Tracking

    /// Called by the speech synthesizer delegate when it is about to speak a range.
    /// `location` and `length` are relative to the utterance text.
    /// `fromOffset` is the base offset to add (= baseOffsetUTF16 in production).
    func simulateWillSpeakRange(location: Int, length: Int, fromOffset: Int) {
        hasStartedSpeech = true
        currentOffsetUTF16 = fromOffset + location
        narration.refreshSleepTimer()
        playbackSession.didChange()
    }

    // MARK: - Cancel Handling

    /// Handles a cancelled utterance callback. If the generation matches the current
    /// generation, transitions to idle. If it doesn't match (stale cancel from a
    /// previous utterance during restart), the callback is ignored.
    func handleCancelledUtterance(generation: Int) {
        guard generation == currentGeneration else { return }
        state = .idle
        narration.stop()
        activeUtteranceID = nil
        deactivateAudioSession()
        playbackSession.didChange()
    }

    private func finishUtterance(id: ObjectIdentifier) {
        guard activeUtteranceID == id else { return }
        activeUtteranceID = nil
        if narration.consumeChapterBoundary(utteranceEndUTF16) {
            currentOffsetUTF16 = utteranceEndUTF16
            state = .paused
        } else {
            state = .idle
            if let cursor = narration.cursor {
                lastNaturalEnd = ReadrNarrationEnd(
                    bookKey: cursor.context.bookKey, title: cursor.context.title,
                    documentEndUTF16: cursor.documentOffset(local: cursor.lengthUTF16),
                    serial: (lastNaturalEnd?.serial ?? 0) &+ 1)
            }
            narration.stop()
        }
        deactivateAudioSession()
        playbackSession.didChange()
    }

    private func cancelUtterance(id: ObjectIdentifier) {
        guard activeUtteranceID == id else { return }
        handleCancelledUtterance(generation: currentGeneration)
    }

    private func activateAudioSession(ready: @escaping @MainActor () -> Void) {
        audioRequestRevision &+= 1
        let request = audioRequestRevision
        let generation = currentGeneration
        audioSessionError = nil
        audioSession.activate(owner: audioOwner) { [weak self] result in
            guard let self, self.audioRequestRevision == request,
                  self.currentGeneration == generation, self.state == .speaking else { return }
            guard self.playbackSession.canReleaseAudioSession else {
                self.audioSession.deactivate(owner: self.audioOwner)
                return
            }
            switch result {
            case .ready: ready()
            case .cancelled:
                self.state = .paused
                self.playbackSession.didChange()
            case .failed(let message):
                self.audioSessionError = message
                self.state = .paused
                self.playbackSession.didChange()
            }
        }
    }

    private func deactivateAudioSession() {
        audioRequestRevision &+= 1
        let request = audioRequestRevision
        guard playbackSession.canReleaseAudioSession else { return }
        audioSession.deactivate(owner: audioOwner) { [weak self] message in
            guard let self, self.audioRequestRevision == request else { return }
            self.audioSessionError = message
        }
    }

    private static func validSpeechOffset(in text: String, requested: Int) -> Int? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var offset = max(requested, 0)
        let view = text.utf16
        guard offset < view.count else { return nil }
        let index = view.index(view.startIndex, offsetBy: offset)
        if String(view[index...]) == nil { offset += 1 }
        return offset < view.count ? offset : nil
    }

    // MARK: - Text Extraction

    /// Extracts text from a ReflowableTextSource starting at the given UTF-16 offset.
    /// Returns the substring from `startOffset` to the end, or empty string if out of range.
    /// If the offset lands inside a surrogate pair, aligns forward to the next valid boundary.
    static func extractText(from source: some ReflowableTextSource, startOffset: Int) -> String {
        let fullText = source.fullText
        let utf16Count = fullText.utf16.count
        guard startOffset >= 0, startOffset < utf16Count else {
            return ""
        }
        let utf16View = fullText.utf16
        var safeOffset = startOffset
        var startIdx = utf16View.index(utf16View.startIndex, offsetBy: safeOffset)

        // If landing inside a surrogate pair, advance past it
        if String(utf16View[startIdx...]) == nil {
            safeOffset = min(safeOffset + 1, utf16Count)
            if safeOffset >= utf16Count { return "" }
            startIdx = utf16View.index(utf16View.startIndex, offsetBy: safeOffset)
        }

        return String(utf16View[startIdx...]) ?? ""
    }
}

// MARK: - AVSpeechSynthesizerDelegate

extension TTSService: AVSpeechSynthesizerDelegate {

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let location = characterRange.location
        let length = characterRange.length
        // Retain the identity until the main-actor hop completes, so a released
        // object's address cannot be reused by a later utterance in this gap.
        nonisolated(unsafe) let retainedUtterance = utterance
        Task { @MainActor in
            guard self.activeUtteranceID == ObjectIdentifier(retainedUtterance) else { return }
            self.simulateWillSpeakRange(
                location: location,
                length: length,
                fromOffset: self.baseOffsetUTF16
            )
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        nonisolated(unsafe) let retainedUtterance = utterance
        Task { @MainActor in
            self.finishUtterance(id: ObjectIdentifier(retainedUtterance))
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        nonisolated(unsafe) let retainedUtterance = utterance
        Task { @MainActor in self.cancelUtterance(id: ObjectIdentifier(retainedUtterance)) }
    }
}
