// Purpose: The user's saved OPDS catalogs, for the pages that list, edit and browse them.
//
// Key decisions:
// - The same storage as before: UserDefaults holds everything except the password, which is in
//   the Keychain under the catalog's id (Bug #133). No new keys and no new fields.
// - One observable owner, so a catalog edited on one page changes the tiles on another.
// - HomeCatalogStore stays the read-only projection the library shell uses.
//
// @coordinates-with: OPDSCatalogListView.swift, OPDSCatalogEditor.swift, OPDSFeedView.swift,
//   HomeSourceLayer.swift

import Combine
import Foundation

@MainActor
final class OPDSCatalogStore: ObservableObject {
    static let shared = OPDSCatalogStore()

    @Published private(set) var catalogs: [OPDSSavedCatalog] = []

    private static let storageKey = "opds.savedCatalogs"
    private let defaults: UserDefaults
    private let keychain: KeychainService

    init(defaults: UserDefaults = .standard,
         keychain: KeychainService = KeychainService(serviceIdentifier: "com.vreader.opds")) {
        self.defaults = defaults
        self.keychain = keychain
        reload()
    }

    /// Reads what is stored: a restored backup or a reset writes the same key.
    func reload() {
        guard let data = defaults.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([OPDSSavedCatalog].self, from: data) else {
            if !catalogs.isEmpty { catalogs = [] }
            return
        }
        // Migrate any legacy plaintext entries: move the password to the Keychain and rewrite
        // UserDefaults without it. One time per catalog.
        var migrates = false
        let hydrated = decoded.map { saved -> OPDSSavedCatalog in
            var catalog = saved
            if let plaintext = catalog.password, !plaintext.isEmpty {
                try? keychain.saveString(plaintext, forAccount: catalog.id.uuidString)
                migrates = true
            }
            if let stored = try? keychain.readString(forAccount: catalog.id.uuidString), !stored.isEmpty {
                catalog.password = stored
            }
            return catalog
        }
        if hydrated != catalogs { catalogs = hydrated }
        if migrates { persist() }
    }

    func catalog(id: UUID) -> OPDSSavedCatalog? {
        catalogs.first { $0.id == id }
    }

    func credentials(id: UUID) -> OPDSCredentials? {
        catalog(id: id).flatMap(HomeCatalogStore.credentials(for:))
    }

    /// Adds the catalog, or replaces the one with its id.
    func save(_ catalog: OPDSSavedCatalog) {
        reload()
        if let index = catalogs.firstIndex(where: { $0.id == catalog.id }) {
            catalogs[index] = catalog
        } else {
            catalogs.append(catalog)
        }
        if let password = catalog.password, !password.isEmpty {
            try? keychain.saveString(password, forAccount: catalog.id.uuidString)
        } else {
            try? keychain.delete(forAccount: catalog.id.uuidString)
        }
        persist()
    }

    func delete(id: UUID) {
        reload()
        // The Keychain entry goes with its catalog, or the password would outlive it.
        try? keychain.delete(forAccount: id.uuidString)
        catalogs.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        let stripped = catalogs.map { catalog -> OPDSSavedCatalog in
            var copy = catalog
            copy.password = nil
            return copy
        }
        if let data = try? JSONEncoder().encode(stripped) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    /// The address as a catalog's: http or https with a host; https when none is written.
    nonisolated static func normalizedURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let address = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: address), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host(), !host.isEmpty else { return nil }
        return url
    }
}
