// `--enable-ai` grants what a user would grant on screen; `--mock-ai` also replaces the translation model.

import Foundation
import Testing
@testable import vreader

#if DEBUG
@MainActor
@Suite("AI launch flags", .serialized)
struct AITestSetupTests {
    private func gates() throws -> (FeatureFlags, AIConsentManager) {
        let defaults = try #require(UserDefaults(suiteName: "AITestSetupTests-\(UUID().uuidString)"))
        return (FeatureFlags(environment: .prod, persistenceDefaults: defaults), AIConsentManager(defaults: defaults))
    }

    @Test func enableAIGrantsTheFlagAndConsentOnly() throws {
        let (flags, consent) = try gates()
        AITestSetup.apply(enableAI: true, featureFlags: flags, consentManager: consent)
        #expect(flags.aiAssistant && consent.hasConsent)
        #expect(!flags.agenticTools, "reading the user's books stays a separate choice")
        #expect(AITestOverride.mockTranslator == nil)
    }

    @Test func aPlainLaunchGrantsNothing() throws {
        let (flags, consent) = try gates()
        AITestSetup.apply(enableAI: false, featureFlags: flags, consentManager: consent)
        #expect(!flags.aiAssistant && !consent.hasConsent)
    }

    @Test func mockAIDoesNotLeakIntoALaterLaunch() throws {
        defer { AITestOverride.mockTranslator = nil }
        let (flags, consent) = try gates()
        AITestSetup.apply(enableAI: false, mockAI: true, mockAIFailTranslate: true,
                          featureFlags: flags, consentManager: consent)
        #expect(AITestOverride.mockTranslator?.failRequests == true)
        AITestSetup.apply(enableAI: true, featureFlags: flags, consentManager: consent)
        #expect(AITestOverride.mockTranslator == nil)
    }

    @Test func delaysAreClamped() {
        #expect(AITestSetup.nanosForDelayMS(2000) == 2_000_000_000)
        #expect(AITestSetup.nanosForDelayMS(-5) == 0)
        #expect(AITestSetup.nanosForDelayMS(Int.max) == 60_000 * 1_000_000)
    }
}
#endif
