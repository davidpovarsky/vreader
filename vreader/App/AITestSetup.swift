// Purpose: DEBUG launch flags for AI verification without a person or a model.
// `--enable-ai` grants the flag and the consent a user would give on screen.
// `--mock-ai` does the same and replaces the translation model with `MockTranslator`.
//
// @coordinates-with: VReaderApp.swift (TestLaunchConfig handling), NavonTextService.swift

#if DEBUG

import Foundation

@MainActor
enum AITestSetup {
    /// Never revokes: a run that configured consent on purpose stays configured.
    static func apply(
        enableAI: Bool,
        mockAI: Bool = false,
        mockAITranslateDelayMS: Int = 0,
        mockAIFailTranslate: Bool = false,
        featureFlags: FeatureFlags,
        consentManager: AIConsentManager
    ) {
        AITestOverride.mockTranslator = mockAI
            ? MockTranslator(requestDelayNanos: nanosForDelayMS(mockAITranslateDelayMS),
                             failRequests: mockAIFailTranslate)
            : nil
        guard enableAI || mockAI else { return }
        featureFlags.setOverride(true, for: .aiAssistant)
        consentManager.grantConsent()
    }

    /// Convert a millisecond delay to nanoseconds without trapping on overflow
    /// (Codex Gate-4 Medium). Negative → 0; a value large enough to overflow the
    /// `* 1_000_000` is capped at a 60s ceiling — a verification harness never
    /// needs a longer in-flight hold, and a typo'd huge value won't crash DEBUG.
    static func nanosForDelayMS(_ ms: Int) -> UInt64 {
        let clampedMS = UInt64(max(0, min(ms, 60_000)))
        return clampedMS * 1_000_000
    }
}

#endif
