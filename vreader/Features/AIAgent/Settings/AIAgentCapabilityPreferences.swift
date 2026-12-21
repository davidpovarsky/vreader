// Purpose: the stored on-device search and text-recognition choices the conversation tools read.
// Older keys in the same record (model backend choices) are left on the device as they are:
// nothing here writes the record.

import Foundation

extension Notification.Name {
    static let aiAgentConfigurationDidChange = Notification.Name("vreader.aiAgent.configurationDidChange")
}

struct AIAgentCapabilityPreferences: Decodable, Sendable, Equatable {
    var isSemanticSearchEnabled = false
    var isOCREnabled = true

    init(isSemanticSearchEnabled: Bool = false, isOCREnabled: Bool = true) {
        self.isSemanticSearchEnabled = isSemanticSearchEnabled
        self.isOCREnabled = isOCREnabled
    }

    private enum CodingKeys: String, CodingKey { case isSemanticSearchEnabled, isOCREnabled }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isSemanticSearchEnabled = try container.decodeIfPresent(Bool.self, forKey: .isSemanticSearchEnabled) ?? false
        isOCREnabled = try container.decodeIfPresent(Bool.self, forKey: .isOCREnabled) ?? true
    }
}

actor AIAgentCapabilityPreferencesStore {
    static let shared = AIAgentCapabilityPreferencesStore()
    static let key = "vreader.ai.capabilityPreferences"
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) { self.userDefaults = userDefaults }

    func load() -> AIAgentCapabilityPreferences {
        userDefaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(AIAgentCapabilityPreferences.self, from: $0) } ?? .init()
    }
}
