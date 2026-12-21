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
    var titles: (String, String) { Self.catalogTitles(titleKey) }

    static func catalogTitles(_ key: String) -> (String, String) {
        (catalogText(key, language: "en"), catalogText(key, language: "he"))
    }

    private static func catalogText(_ key: String, language: String) -> String {
        Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))?
            .localizedString(forKey: key, value: key, table: nil) ?? key
    }

    private var titleKey: String {
        switch self {
        case .passage: "Read a bounded passage up to the reader’s position"
        case .toc: "List this book’s table of contents"
        case .library: "List books in the library"
        case .search: "Search indexed library books"
        case .notes: "Read notes, highlights and bookmarks in this book"
        case .searchNotes: "Search notes, highlights and bookmarks in this book"
        }
    }

    var needsQuery: Bool { self == .search || self == .searchNotes }
    /// Reads of the app's own store. Its history must exist and stay unchanged.
    var needsStoreHistory: Bool { self != .passage && self != .toc }

    func hasDeliveryAuthority(storeHistory: Bool) -> Bool { !needsStoreHistory || storeHistory }

    var isLibrary: Bool { self == .library || self == .search }

    /// "Ask" is answered by Hanlin's own approval prompt. Only an explicit "deny" hides a tool.
    func allowed(_ preferences: AIAgentPreferences, library: Bool, reader: Bool) -> Bool {
        if isLibrary {
            return library && !reader && preferences.decision(for: .readOtherBooks) != .deny
        }
        guard reader, preferences.decision(for: .readCurrentBook) != .deny else { return false }
        return library || self == .passage || self == .toc
    }

    /// An async policy read can become stale before returning to the host.
    /// Recheck the canonical backing value in the same turn that releases content.
    func allowsPublication(library: Bool, reader: Bool,
                           store: any PreferenceStoring = UserDefaultsPreferenceStore()) -> Bool {
        guard let current = AIAgentPreferencesStore.current(store) else { return false }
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

    /// Use the shipping library tool implementations. Hanlin's prompt approved the call.
    @MainActor func libraryResult(_ library: PersistenceActor, query: String?,
                       authorize: @MainActor () async throws -> Void) async throws -> String {
        try await authorize()
        let store = try await AgenticToolRegistryBuilder.openIndex()
        try await authorize()
        let backend = LibrarySearchBackendAdapter(library: library, index: store, search: SearchService(store: store))
        let gate = NavonToolRunner.gate([.readOtherBooks])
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
