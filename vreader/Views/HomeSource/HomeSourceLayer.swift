// Purpose: Which source the library shell shows, and its read-only view of the saved OPDS catalogs.

import Foundation

enum HomeSourceSelection: Hashable {
    case library
    case hebrewBooks
    case catalog(UUID)
}

/// Read-only projection of the existing upstream OPDS catalog storage.
///
/// OPDSCatalogStore is the sole writer. Keeping storage ownership there
/// avoids duplicating upstream behavior and makes future merges low-conflict.
enum HomeCatalogStore {
    private static let storageKey = "opds.savedCatalogs"
    private static let keychainServiceIdentifier = "com.vreader.opds"

    static func loadCatalogs(
        defaults: UserDefaults = .standard
    ) -> [OPDSSavedCatalog] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([OPDSSavedCatalog].self, from: data)
        else {
            return []
        }

        let keychain = KeychainService(serviceIdentifier: keychainServiceIdentifier)

        return decoded.map { catalog in
            var hydrated = catalog
            if let stored = try? keychain.readString(forAccount: catalog.id.uuidString),
               !stored.isEmpty {
                hydrated.password = stored
            }
            return hydrated
        }
    }

    static func credentials(for catalog: OPDSSavedCatalog) -> OPDSCredentials? {
        guard let username = catalog.username,
              let password = catalog.password,
              !username.isEmpty
        else {
            return nil
        }
        return OPDSCredentials(username: username, password: password, catalogURL: OPDSCatalogStore.normalizedURL(catalog.url))
    }
}
