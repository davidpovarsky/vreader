import AI_Hanlin
import Foundation
import NookKit
import NookReaderUI
import SwiftUI

/// One of the models configured in Hanlin. Its endpoint and key stay inside the SDK.
/// Translation rows record `id` in their existing `providerProfileID` column.
struct NavonTextModel: Sendable, Equatable {
    let id: UUID
    let name: String
}

extension NavonTextModel {
    init(_ model: HanlinApplicationModel) { self.init(id: model.id, name: model.displayName) }
}

protocol NavonTextModelResolving: Sendable {
    /// The given model, or for nil the one Hanlin would give a new chat.
    /// Throws while there is no consent or no ready model.
    func textModel(_ id: UUID?) async throws -> NavonTextModel
}

/// Runs one text request on a Hanlin model through the SDK's `prepareModelForHost`.
/// There is no conversation, tool, provider client or key here.
struct NavonTextService: TranslationRequestSending, NavonTextModelResolving {
    enum Failure: LocalizedError, Equatable {
        case modelMissing, incomplete

        var errorDescription: String? {
            switch self {
            case .modelMissing: String(localized: "That model is no longer available. Choose another one.")
            case .incomplete: String(localized: "The model did not finish its answer. Try again.")
            }
        }
    }

    private static let maximumAnswerBytes = 2_000_000

    @MainActor
    func textModel(_ id: UUID?) async throws -> NavonTextModel {
        guard NavonOwner.authorized else { throw AIError.consentRequired }
        #if DEBUG
        if let mock = AITestOverride.mockTranslator { return try await mock.textModel(id) }
        #endif
        guard let id else { return .init(try await NavonOwner.shared.defaultModel()) }
        guard let model = try NavonOwner.shared.context().models().first(where: { $0.id == id }) else {
            throw Failure.modelMissing
        }
        return .init(model)
    }

    @MainActor
    func sendTranslationRequest(_ request: AIRequest, using model: NavonTextModel) async throws -> AIResponse {
        guard NavonOwner.authorized else { throw AIError.consentRequired }
        #if DEBUG
        if let mock = AITestOverride.mockTranslator {
            return try await mock.sendTranslationRequest(request, using: model)
        }
        #endif
        let answer = try await self.answer(request.userPrompt ?? request.contextText, system: nil, using: model)
        return AIResponse(content: answer, actionType: request.actionType,
                          promptVersion: request.promptVersion, createdAt: .now)
    }

    /// The complete answer. `onPartial` gets the whole text so far.
    @MainActor
    func answer(_ prompt: String, system: String?, using model: NavonTextModel,
                onPartial: @Sendable (String) -> Void = { _ in }) async throws -> String {
        guard NavonOwner.authorized else { throw AIError.consentRequired }
        // Consent holds for this request only: the SDK repeats the check before every network attempt.
        let consent = AIConsentManager().consentDate
        let host = try await NavonOwner.shared.context().prepareModelForHost(model.id) {
            guard NavonOwner.authorized, AIConsentManager().consentDate == consent else {
                throw NavonBoundary.unavailable
            }
        }
        let stream = try await host.engine.stream(
            messages: [.init(role: .user, text: prompt)],
            baseSystemPrompt: system, tools: [], maxSteps: 1, prepareStep: { .init(activeToolAliases: []) })
        var answer = ""
        var finish: String?
        for try await event in stream {
            try Task.checkCancellation()
            switch event {
            case .textDelta(let text):
                answer += text
                guard answer.utf8.count <= Self.maximumAnswerBytes else { throw Failure.incomplete }
                onPartial(answer)
            case .finished(let reason, _): finish = reason
            case .cancelled: throw CancellationError()
            default: break
            }
        }
        try Task.checkCancellation()
        guard Self.isComplete(finish), !answer.isEmpty else { throw Failure.incomplete }
        return answer
    }

    /// Providers name a normal end differently. A cut-off or filtered answer must not be cached.
    static func isComplete(_ reason: String?) -> Bool {
        guard let reason else { return false }
        return !["length", "max_tokens", "max-tokens", "model_context_window_exceeded", "content_filter",
                 "content-filter", "safety", "recitation", "refusal", "error"].contains(reason.lowercased())
    }
}

extension ChapterTranslationService {
    /// Shared by bilingual reading, re-translation and whole-book translation, so all use one cache.
    static func hanlin() -> ChapterTranslationService {
        ChapterTranslationService(sender: NavonTextService(), store: ChapterTranslationStore.shared,
                                  promptVersion: "bilingual-v1")
    }
}

extension NavonTextService {
    /// Article translation, summaries and categories use the same consent and Hanlin model as books.
    @MainActor static func installForArticles() {
        // Without consent or a model, an article's Translate opens the same settings as a book's.
        ArticleModelSetup.view = { AnyView(NavigationStack { NavonSettingsDestination() }) }
        ArticleModel.install(.init(
            isAllowed: { NavonOwner.authorized },
            isReady: { (try? await NavonTextService().textModel(nil)) != nil },
            answer: { system, prompt, onPartial in
                let service = NavonTextService()
                let model = try await service.textModel(nil)
                #if DEBUG
                if AITestOverride.mockTranslator != nil {
                    return try await service.sendTranslationRequest(
                        AIRequest(actionType: .translate, bookFingerprint: nil, locator: nil,
                                  contextText: prompt, userPrompt: prompt, targetLanguage: nil,
                                  promptVersion: "article"),
                        using: model).content
                }
                #endif
                return try await service.answer(prompt, system: system, using: model, onPartial: onPartial)
            }))
    }
}
