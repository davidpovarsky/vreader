import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// The same read-only action and policy apply regardless of the model.
enum NavonReadAction: String, CaseIterable {
    case passage = "asufa_read_so_far"
    case toc = "asufa_read_toc"
    case library = "asufa_list_library"
    case search = "asufa_search_library"
    case notes = "asufa_read_notes"
    case searchNotes = "asufa_search_notes"

    /// English and Hebrew titles for the tool descriptor, both read from the catalog.
    var titles: (String, String) {
        (Self.catalogText(titleKey, language: "en"), Self.catalogText(titleKey, language: "he"))
    }

    private static func catalogText(_ key: String, language: String) -> String {
        Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))?
            .localizedString(forKey: key, value: key, table: nil) ?? key
    }

    private var titleKey: String {
        switch self {
        case .passage: "Read a bounded passage up to the reader’s position"
        case .toc: "List chapter titles from the bounded passage"
        case .library: "List books in the library"
        case .search: "Search indexed library books"
        case .notes: "Read notes in the bounded passage"
        case .searchNotes: "Search notes in the bounded passage"
        }
    }

    var needsQuery: Bool { self == .search || self == .searchNotes }
    var needsNoteHistory: Bool { self == .notes || self == .searchNotes }

    func hasDeliveryAuthority(noteHistory: Bool) -> Bool {
        self == .passage || self == .toc || (needsNoteHistory && noteHistory)
    }

    var isLibrary: Bool { self == .library || self == .search }

    func allowed(_ preferences: AIAgentPreferences, library: Bool, reader: Bool) -> Bool {
        if isLibrary {
            return library && !reader && preferences.decision(for: .readOtherBooks) == .allow
        }
        guard reader, preferences.decision(for: .readCurrentBook) == .allow else { return false }
        return library || self == .passage || self == .toc
    }

    /// An async policy read can become stale before returning to the host.
    /// Recheck the canonical backing value in the same turn that releases content.
    func allowsPublication(library: Bool, reader: Bool,
                           store: any PreferenceStoring = UserDefaultsPreferenceStore()) -> Bool {
        guard let raw = store.string(forKey: AIAgentPreferencesStore.defaultStorageKey) else {
            return allowed(.default, library: library, reader: reader)
        }
        guard let current = try? JSONDecoder().decode(AIAgentPreferences.self, from: Data(raw.utf8)) else {
            return false
        }
        return allowed(current, library: library, reader: reader)
    }

    func validQuery(_ input: String) -> String? {
        guard needsQuery, input.unicodeScalars.count <= 256 else { return nil }
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) ? nil : value
    }

    var schema: Data {
        if needsQuery {
            return Data(#"{"type":"object","properties":{"query":{"type":"string","minLength":1,"maxLength":256}},"required":["query"],"additionalProperties":false}"#.utf8)
        }
        return Data(#"{"type":"object","properties":{},"additionalProperties":false}"#.utf8)
    }

    func query(_ arguments: HanlinJSONValue) throws -> String? {
        guard case .object(let fields) = arguments else { throw HanlinHostError.invalidArguments }
        if !needsQuery && fields.keys.isEmpty { return nil }
        guard fields.keys == ["query"], case .string(let value)? = fields["query"],
              let query = validQuery(value) else { throw HanlinHostError.invalidArguments }
        return query
    }

    /// Use the shipping library tool implementations. Their product gate
    /// cannot raise a legacy dialog. Missing or ask-only grants are denied.
    @MainActor func libraryResult(_ library: PersistenceActor, query: String?,
                       authorize: @MainActor () async throws -> Void) async throws -> String {
        try await authorize()
        let store = try await Task.detached { try PersistentSearchIndex.makeStoreStrict() }.value
        try await authorize()
        let backend = LibrarySearchBackendAdapter(library: library, index: store, search: SearchService(store: store))
        let gate = AIAgentToolExecutionGate.productionUnavailable()
        let result: ToolResult
        switch self {
        case .library:
            result = await ListLibraryTool(
                backend: backend, currentBookFingerprintKey: nil, authorizationGate: gate
            ).run(.object([:]))
        case .search:
            guard let query else { throw HanlinHostError.invalidArguments }
            result = await SearchOtherBooksTool(
                backend: backend, currentBookFingerprintKey: nil, authorizationGate: gate
            ).run(.object(["query": .string(query)]))
        default: throw HanlinHostError.unknownTool
        }
        try await authorize()
        guard !result.isError else { throw HanlinHostError.denied }
        return result.content
    }
}
