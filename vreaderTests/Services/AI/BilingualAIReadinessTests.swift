// Bilingual reading is ready exactly when Hanlin can name a model for it.

import Foundation
import Testing
@testable import vreader

@Suite("Bilingual readiness follows the Hanlin model")
struct BilingualAIReadinessTests {
    @Test func aModelMakesItReady() async {
        let model = NavonTextModel(id: UUID(), name: "Model")
        let models = StubProviderConfigResolver(result: .success(model))
        #expect(await BilingualAIReadiness.model(models) == model)
    }

    @Test(arguments: [AIError.featureDisabled, .invalidResponse]) func missingAccessIsNotReady(_ error: AIError) async {
        let models = StubProviderConfigResolver(result: .failure(error))
        #expect(await BilingualAIReadiness.model(models) == nil)
    }

    @Test func aCutOffOrFilteredAnswerIsNeverComplete() {
        for reason in ["stop", "end_turn", "STOP", "completed"] { #expect(NavonTextService.isComplete(reason)) }
        for reason in ["length", "max_tokens", "MAX_TOKENS", "SAFETY", "content-filter", nil] {
            #expect(!NavonTextService.isComplete(reason))
        }
    }

    @MainActor @Test func nothingIsSentWithoutConsent() async {
        guard !NavonOwner.authorized else { return }
        let request = AIRequest(actionType: .translate, bookFingerprint: nil, locator: nil, contextText: "",
                                userPrompt: "טקסט", targetLanguage: nil, promptVersion: "v")
        await #expect(throws: AIError.self) {
            try await NavonTextService().sendTranslationRequest(request, using: .init(id: UUID(), name: "Model"))
        }
        await #expect(throws: AIError.self) { try await NavonTextService().textModel(nil) }
    }
}
