// `--enable-ai` turns the assistant's flag on; `--mock-ai` also replaces the translation model.

import Foundation
import Testing
@testable import vreader

#if DEBUG
@MainActor
@Suite("AI launch flags", .serialized)
struct AITestSetupTests {
    private func gates() throws -> FeatureFlags {
        let defaults = try #require(UserDefaults(suiteName: "AITestSetupTests-\(UUID().uuidString)"))
        return FeatureFlags(environment: .prod, persistenceDefaults: defaults)
    }

    @Test func enableAITurnsOnTheFlagOnly() throws {
        let flags = try gates()
        AITestSetup.apply(enableAI: true, featureFlags: flags)
        #expect(flags.aiAssistant)
        #expect(AITestOverride.mockTranslator == nil)
    }

    @Test func mockAIDoesNotLeakIntoALaterLaunch() throws {
        defer { AITestOverride.mockTranslator = nil }
        let flags = try gates()
        AITestSetup.apply(enableAI: false, mockAI: true, mockAIFailTranslate: true,
                          featureFlags: flags)
        #expect(AITestOverride.mockTranslator?.failRequests == true)
        AITestSetup.apply(enableAI: true, featureFlags: flags)
        #expect(AITestOverride.mockTranslator == nil)
    }

    @Test func delaysAreClamped() {
        #expect(AITestSetup.nanosForDelayMS(2000) == 2_000_000_000)
        #expect(AITestSetup.nanosForDelayMS(-5) == 0)
        #expect(AITestSetup.nanosForDelayMS(Int.max) == 60_000 * 1_000_000)
    }
}
#endif
