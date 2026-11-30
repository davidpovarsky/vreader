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
    private(set) var currentOffsetUTF16: Int = 0
    private(set) var hasStartedSpeech = false
    var isPreparingSpeech: Bool { state == .speaking && !hasStartedSpeech }
    let narration: ReadrNarrationController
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
    private var baseOffsetUTF16: Int = 0
    private var activeUtteranceID: ObjectIdentifier?
    private var utteranceEndUTF16 = 0
    /// Generation counter to prevent stale didCancel callbacks from clearing state
    /// during a stop→restart sequence. Incremented on each startSpeaking() call.
    private(set) var currentGeneration: Int = 0
    /// Flag set during restart to prevent didCancel from clearing state.
    private var isRestarting: Bool = false
    /// Count of `didCancel` callbacks expected from in-flight restarts that must
    /// NOT clear state (the outgoing utterance's cancel when `startSpeaking`
    /// stops a currently-active utterance before starting a new one). A
    /// `didCancel` with no pending restart is a TERMINAL cancel — an external
    /// stop or a synthesizer FAILURE (e.g. the cloud `HTTPSpeechSynthesizer`
    /// surfacing a network error, feature #72 WI-5) — and must return the state
    /// machine to idle. The previous `state == .speaking` heuristic could not
    /// tell these apart, so a mid-speech cloud-TTS failure wedged the bar in
    /// `.speaking` with no audio (feature #72 C5).
    private var pendingRestartCancels: Int = 0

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
        synthesizerFactory: () -> SpeechSynthesizing = { TTSService.defaultSynthesizer() },
        preferences: UserDefaults? = nil, now: @escaping () -> Date = Date.init
    ) {
        self.synthesizer = synthesizerFactory()
        let http = synthesizer as? HTTPSpeechSynthesizer
        narration = ReadrNarrationController(isHTTP: http != nil,
            httpVoice: http?.configuredVoiceIdentifier, preferences: preferences, now: now)
        super.init()
        narration.service = self
        if let saved = narration.restoredRate, saved.isFinite { _rate = min(max(saved, 0), 1) }

        // Feature #72 WI-0: wire the delegate generically via the protocol's
        // `delegateTarget` — works for ANY `SpeechSynthesizing` (on-device,
        // XCUITest mock, and the forthcoming HTTPSpeechSynthesizer adapter)
        // without type-casing. Previously only `SystemSpeechSynthesizer` /
        // `XCUITestMockSpeechSynthesizer` were special-cased, so a new adapter
        // would silently receive no callbacks.
        synthesizer.delegateTarget = self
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
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              max(fromOffset, 0) < text.utf16.count else { return }
        playbackIntentRevision &+= 1
        narration.configure(text: text, context: context)
        enqueueSpeech(text: text, fromOffset: fromOffset)
    }

    func restartNarrationAtCursor() { restartNarration(fromOffset: currentOffsetUTF16) }

    func restartNarration(fromOffset: Int) {
        guard state != .idle, let cursor = narration.cursor else { return }
        let wasPaused = state == .paused
        enqueueSpeech(text: cursor.text, fromOffset: fromOffset)
        if wasPaused { pause() }
    }

    private func enqueueSpeech(text: String, fromOffset: Int) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let clampedOffset = max(fromOffset, 0)

        // Validate offset is within text
        let utf16Count = text.utf16.count
        guard clampedOffset < utf16Count else { return }

        // Safely convert UTF-16 offset to String.Index, aligning to character boundary.
        // If the offset lands inside a surrogate pair, align forward to the next valid boundary.
        let utf16View = text.utf16
        var safeOffset = clampedOffset
        var startIndex = utf16View.index(utf16View.startIndex, offsetBy: safeOffset)

        // Check if we landed inside a surrogate pair (low surrogate without preceding high)
        // by attempting to create a valid String from this position onward.
        // If String() returns nil, advance past the partial surrogate.
        if String(utf16View[startIndex...]) == nil {
            safeOffset = min(safeOffset + 1, utf16Count)
            if safeOffset >= utf16Count { return }
            startIndex = utf16View.index(utf16View.startIndex, offsetBy: safeOffset)
        }

        let endOffset = min(narration.sleepBoundaryUTF16 ?? utf16Count, utf16Count)
        guard endOffset > safeOffset else { return }
        let endIndex = utf16View.index(utf16View.startIndex, offsetBy: endOffset)
        guard let substring = String(utf16View[startIndex..<endIndex]), !substring.isEmpty else { return }

        // Configure audio session for TTS playback (bug #96)
        #if canImport(AVFoundation)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // Non-fatal: TTS may still work on some devices without explicit session
        }
        #endif

        // Increment generation to invalidate any pending didCancel from old utterance
        currentGeneration += 1

        // Set restarting flag to prevent didCancel from clearing state
        isRestarting = true
        // Stop any current speech. The Bool result reports whether an utterance
        // was actually stopped — i.e. whether a didCancel for the OUTGOING
        // utterance will follow. Arm `pendingRestartCancels` from THAT result,
        // not from `state`: `state` lags the backend (didFinish/didCancel update
        // it via a Task hop), so a restart issued just after natural completion
        // would see `state == .speaking` yet stop nothing and emit no cancel,
        // leaking the counter and swallowing the next terminal cancel
        // (Gate-4 round-2 H1).
        let didStopActiveUtterance = synthesizer.stopSpeaking()
        isRestarting = false
        if didStopActiveUtterance {
            pendingRestartCancels += 1
        }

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
        synthesizer.speak(utterance)
        state = .speaking
    }

    /// Pauses speech. No-op if not currently speaking.
    func pause() {
        playbackIntentRevision &+= 1
        guard state == .speaking else { return }
        synthesizer.pauseSpeaking()
        state = .paused
    }

    /// Resumes paused speech. No-op if not currently paused.
    func resume() {
        playbackIntentRevision &+= 1
        guard state == .paused else { return }
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
            state = .speaking
        } else if let cursor = narration.cursor {
            // End-of-chapter sleep finished its bounded utterance. Resume from
            // the retained next-chapter cursor instead of resuming dead audio.
            enqueueSpeech(text: cursor.text, fromOffset: currentOffsetUTF16)
        }
    }

    /// Stops speech and returns to idle. No-op if already idle.
    func stop() {
        playbackIntentRevision &+= 1
        narration.stop()
        guard state != .idle else { return }
        synthesizer.stopSpeaking()
        activeUtteranceID = nil
        state = .idle
        currentOffsetUTF16 = 0
        baseOffsetUTF16 = 0

        // Release audio session so other audio resumes (bug #96 audit)
        #if canImport(AVFoundation)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    // MARK: - Position Tracking

    /// Called by the speech synthesizer delegate when it is about to speak a range.
    /// `location` and `length` are relative to the utterance text.
    /// `fromOffset` is the base offset to add (= baseOffsetUTF16 in production).
    func simulateWillSpeakRange(location: Int, length: Int, fromOffset: Int) {
        hasStartedSpeech = true
        currentOffsetUTF16 = fromOffset + location
        narration.refreshSleepTimer()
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
    }

    private func finishUtterance(id: ObjectIdentifier) {
        guard activeUtteranceID == id else { return }
        activeUtteranceID = nil
        if narration.consumeChapterBoundary(utteranceEndUTF16) {
            currentOffsetUTF16 = utteranceEndUTF16
            state = .paused
        } else {
            state = .idle
            narration.stop()
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.activeUtteranceID == id else { return }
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
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            self.finishUtterance(id: id)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in
            // A restart (startSpeaking → stopSpeaking → speak) emits a didCancel
            // for the OUTGOING utterance that must NOT clear the new utterance's
            // state. Those are counted in `pendingRestartCancels`; consume one
            // and ignore. A didCancel with NO pending restart is terminal — an
            // external stop (state already .idle, harmless) or a synthesizer
            // FAILURE mid-speech (cloud HTTPSpeechSynthesizer surfacing an error,
            // feature #72 WI-5) — so return the state machine to idle rather than
            // leaving the control bar wedged in .speaking with no audio.
            if self.pendingRestartCancels > 0 {
                self.pendingRestartCancels -= 1
                return
            }
            self.state = .idle
            self.activeUtteranceID = nil
            self.narration.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
