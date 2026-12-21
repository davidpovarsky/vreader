// Purpose: whether bilingual reading can translate now, by the same path a translation takes:
// the user's consent, then the model Hanlin would give a new chat.

import Foundation

enum BilingualAIReadiness {
    /// The model translations would use, or nil while consent or a model is missing.
    static func model(_ models: any NavonTextModelResolving = NavonTextService()) async -> NavonTextModel? {
        try? await models.textModel(nil)
    }
}
