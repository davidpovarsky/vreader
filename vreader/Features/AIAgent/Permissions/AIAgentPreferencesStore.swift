// Purpose: Actor-isolated lightweight persistence for AI-agent preferences.
// The injected PreferenceStoring backend keeps tests isolated from app defaults.

import Foundation
import os

protocol AIAgentPreferencesStoring: Sendable {
    func load() async -> AIAgentPreferences
    func setDecision(
        _ decision: AIToolPermissionDecision,
        for category: AIToolPermissionCategory
    ) async
    func setReadAheadMode(_ mode: AIReadAheadMode) async
}

actor AIAgentPreferencesStore: AIAgentPreferencesStoring {
    static let shared = AIAgentPreferencesStore()
    static let defaultStorageKey = "ai.agent.preferences.v1"

    private nonisolated let readRevision = OSAllocatedUnfairLock(initialState: UInt64(0))
    nonisolated var currentBookRevision: UInt64 { readRevision.withLock { $0 } }

    private nonisolated let anyRevision = OSAllocatedUnfairLock(initialState: UInt64(0))
    /// Changes with every permission or read-ahead edit, including an edit and its reversal.
    nonisolated var permissionRevision: UInt64 { anyRevision.withLock { $0 } }

    /// The stored policy, or nil when it cannot be read. Never falls back to a looser one.
    nonisolated static func current(_ store: any PreferenceStoring = UserDefaultsPreferenceStore()) -> AIAgentPreferences? {
        guard let raw = store.string(forKey: defaultStorageKey) else { return .default }
        return try? JSONDecoder().decode(AIAgentPreferences.self, from: Data(raw.utf8))
    }

    private let preferences: any PreferenceStoring
    private let storageKey: String

    init(
        preferences: any PreferenceStoring = UserDefaultsPreferenceStore(),
        storageKey: String = AIAgentPreferencesStore.defaultStorageKey
    ) {
        self.preferences = preferences
        self.storageKey = storageKey
    }

    func load() -> AIAgentPreferences {
        guard let raw = preferences.string(forKey: storageKey),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(AIAgentPreferences.self, from: data) else {
            return .default
        }
        return decoded
    }

    func setDecision(
        _ decision: AIToolPermissionDecision,
        for category: AIToolPermissionCategory
    ) {
        var value = load()
        let changesRead = category == .readCurrentBook && value.decision(for: category) != decision
        if changesRead { readRevision.withLock { $0 &+= 1 } }
        defer { if changesRead { readRevision.withLock { $0 &+= 1 } } }
        value.setDecision(decision, for: category)
        persist(value)
    }

    func setReadAheadMode(_ mode: AIReadAheadMode) {
        var value = load()
        value.setReadAheadMode(mode)
        persist(value)
    }

    private func persist(_ value: AIAgentPreferences) {
        anyRevision.withLock { $0 &+= 1 }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value),
              let raw = String(data: data, encoding: .utf8) else {
            return
        }
        preferences.set(raw, forKey: storageKey)
    }
}

/// In-memory implementation of AIAgentPreferencesStoring for isolated tests.
final class InMemoryAIAgentPreferencesStore: AIAgentPreferencesStoring, @unchecked Sendable {
    var preferences: AIAgentPreferences

    init(preferences: AIAgentPreferences = .default) {
        self.preferences = preferences
    }

    func load() async -> AIAgentPreferences {
        preferences
    }

    func setDecision(
        _ decision: AIToolPermissionDecision,
        for category: AIToolPermissionCategory
    ) async {
        preferences.setDecision(decision, for: category)
    }

    func setReadAheadMode(_ mode: AIReadAheadMode) async {
        preferences.setReadAheadMode(mode)
    }
}
