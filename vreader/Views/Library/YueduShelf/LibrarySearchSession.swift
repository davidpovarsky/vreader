// The host's side of the search page: what upstream's SearchAggregator, LibrarySearchModel and
// UnifiedSearchModel are to its book sources, this is to the text of the reader's own books,
// HebrewBooks and the saved OPDS catalogs. It calls the services the app already has; it holds
// no index and stores nothing. Titles and authors in the library are matched as you type, by
// `LibraryContainerModel`; everything here is asked on submit only.
import Foundation

/// A place asked on submit.
enum LibrarySearchPlace: Hashable, Sendable {
    case bookText
    case hebrewBooks
    case catalog(UUID)

    var key: String {
        switch self {
        case .bookText: "bookText"
        case .hebrewBooks: "hebrewBooks"
        case .catalog(let id): "catalog:" + id.uuidString
        }
    }
}

/// Which places a submit asks: all of them, or a choice. Kept in user defaults.
struct LibrarySearchScope: Equatable, RawRepresentable {
    static let storageKey = "library.search.scope"
    static let all = LibrarySearchScope(chosen: nil)

    /// Nil asks every place, a catalog added later among them.
    var chosen: Set<String>?

    init(chosen: Set<String>?) { self.chosen = chosen }

    init?(rawValue: String) {
        if rawValue.isEmpty {
            chosen = nil
        } else {
            guard let keys = try? JSONDecoder().decode([String].self, from: Data(rawValue.utf8)) else { return nil }
            chosen = Set(keys)
        }
    }

    var rawValue: String {
        guard let chosen, let data = try? JSONEncoder().encode(chosen.sorted()) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    func resolved(from places: [LibrarySearchPlace]) -> [LibrarySearchPlace] {
        guard let chosen else { return places }
        return places.filter { chosen.contains($0.key) }
    }
}

/// A passage in one of the reader's books.
struct BookTextMatch: Identifiable, Sendable {
    let id: String
    let book: LibraryBookItem
    let snippet: String
    let locator: Locator
}

struct CatalogSearchMatch: Identifiable, Sendable {
    let id: String
    let catalogID: UUID
    let entry: OPDSEntry
    let baseURL: URL?

    /// The file to download: an EPUB before a PDF, as on the catalog's own page.
    var bookLink: OPDSLink? {
        let links = entry.acquisitionLinks
        return links.first { Self.fileExtension(of: $0) == "epub" }
            ?? links.first { Self.fileExtension(of: $0) == "pdf" } ?? links.first
    }

    static func fileExtension(of link: OPDSLink) -> String {
        for known in ["epub", "pdf", "mobi"] where link.type?.localizedCaseInsensitiveContains(known) == true {
            return known
        }
        let named = URL(string: link.href)?.pathExtension.lowercased() ?? ""
        return named.isEmpty ? "epub" : named
    }
}

/// A place that could not answer, with why.
struct LibrarySearchFailure: Identifiable, Equatable {
    let id: String
    let name: String
    let reason: String

    var line: String { name + ": " + reason }
}

@MainActor
@Observable
final class LibrarySearchSession {
    private(set) var submittedQuery = ""
    private(set) var textMatches: [BookTextMatch] = []
    /// Books whose text has no usable index, so it was not searched.
    private(set) var unindexedBookCount = 0
    private(set) var hebrewBooks: [HebrewBooksCatalogBook] = []
    private(set) var catalogMatches: [UUID: [CatalogSearchMatch]] = [:]
    private(set) var failures: [LibrarySearchFailure] = []
    private(set) var isPaused = false
    private(set) var total = 0
    private var remaining: [LibrarySearchPlace] = []
    /// The kind chip's choice; nil lists every kind. Kept while the window lives.
    var kindFilter: LibrarySearchKind?

    @ObservationIgnored private var tasks: [LibrarySearchPlace: Task<Void, Never>] = [:]
    @ObservationIgnored private var books: [LibraryBookItem] = []
    @ObservationIgnored private var catalogs: [OPDSSavedCatalog] = []

    nonisolated static let resultLimit = 60

    var isInProgress: Bool { !remaining.isEmpty }
    var isSearching: Bool { isInProgress && !isPaused }
    var completed: Int { total - remaining.count }

    func start(
        _ query: String, places: [LibrarySearchPlace], books: [LibraryBookItem], catalogs: [OPDSSavedCatalog]
    ) {
        clear()
        submittedQuery = query
        self.books = books
        self.catalogs = catalogs
        remaining = places
        total = places.count
        run()
    }

    /// Stops the places still being asked; `resume()` asks them again.
    func pause() {
        guard isInProgress else { return }
        isPaused = true
        cancelTasks()
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        run()
    }

    func clear() {
        cancelTasks()
        submittedQuery = ""
        textMatches = []
        unindexedBookCount = 0
        hebrewBooks = []
        catalogMatches = [:]
        failures = []
        isPaused = false
        remaining = []
        total = 0
    }

    private func cancelTasks() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
    }

    private func run() {
        for place in remaining {
            tasks[place] = Task { [weak self] in await self?.ask(place) }
        }
    }

    private func ask(_ place: LibrarySearchPlace) async {
        let query = submittedQuery
        do {
            switch place {
            case .bookText:
                let answer = try await Self.searchText(of: books, for: query)
                try Task.checkCancellation()
                textMatches = answer.matches
                unindexedBookCount = answer.unindexed
            case .hebrewBooks:
                // Installing the catalog is a large download, which a search does not start.
                guard try await HebrewBooksCatalogService.shared.databaseExists() else {
                    throw LibrarySearchError.hebrewBooksNotInstalled
                }
                let found = try await HebrewBooksCatalogService.shared.books(
                    matching: query, limit: Self.resultLimit, offset: 0)
                try Task.checkCancellation()
                hebrewBooks = found
            case .catalog(let id):
                guard let catalog = catalogs.first(where: { $0.id == id }) else { break }
                let found = try await OPDSCatalogSearch.search(catalog, for: query, limit: Self.resultLimit)
                try Task.checkCancellation()
                catalogMatches[id] = found
            }
        } catch {
            // Paused, cleared or asked again: the place is still to be asked, or no longer is.
            guard !Task.isCancelled else { return }
            failures.append(LibrarySearchFailure(id: place.key, name: name(of: place), reason: error.localizedDescription))
        }
        guard !Task.isCancelled else { return }
        tasks[place] = nil
        remaining.removeAll { $0 == place }
    }

    private func name(of place: LibrarySearchPlace) -> String {
        switch place {
        case .bookText: LibrarySearchKind.bookText.title
        case .hebrewBooks: LibrarySearchKind.hebrewBooks.title
        case .catalog(let id): catalogs.first { $0.id == id }?.name ?? String(localized: "Catalog")
        }
    }

    // MARK: - Book text

    /// The persisted index the reader builds, through the same safety gate the assistant's
    /// library search uses. A book without a sound index is counted, not searched.
    private nonisolated static func searchText(
        of books: [LibraryBookItem], for query: String
    ) async throws -> (matches: [BookTextMatch], unindexed: Int) {
        // Opening the store is slow; keep it, and the queries, off the main actor.
        let work = Task.detached(priority: .userInitiated) { () -> (matches: [BookTextMatch], unindexed: Int) in
            let store = try PersistentSearchIndex.makeStoreStrict()
            let service = SearchService(store: store)
            var matches: [BookTextMatch] = []
            var unindexed = 0
            for book in books {
                try Task.checkCancellation()
                guard let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey) else { continue }
                let key = book.fingerprintKey
                let state = LibraryIndexState(
                    isIndexed: store.isBookIndexed(fingerprintKey: key),
                    requiresReindex: store.requiresReindex(fingerprintKey: key),
                    segmentOffsets: store.getSegmentBaseOffsets(fingerprintKey: key),
                    requiresNormalizationReindex: store.requiresNormalizationReindex(fingerprintKey: key))
                switch LibraryBookSearchGate.evaluate(format: fingerprint.format.rawValue, state: state) {
                case .excluded:
                    unindexed += 1
                case .searchable(let offsets):
                    guard matches.count < resultLimit else { continue }
                    if let offsets { service.restoreSegmentOffsets(fingerprint: fingerprint, offsets: offsets) }
                    let page = try await service.search(
                        query: query, bookFingerprint: fingerprint, page: 0, pageSize: 3)
                    matches += page.results.prefix(3).map {
                        BookTextMatch(id: $0.id, book: book, snippet: plain($0.snippet), locator: $0.locator)
                    }
                }
            }
            return (matches, unindexed)
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    /// A snippet without its highlight marks, on one line.
    nonisolated static func plain(_ snippet: String) -> String {
        snippet
            .replacingOccurrences(of: "<b>", with: "")
            .replacingOccurrences(of: "</b>", with: "")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

/// The result groups, and the kind chip's choices, in the order they are listed.
enum LibrarySearchKind: CaseIterable, Hashable {
    case library, bookText, hebrewBooks, catalogs

    var title: String {
        switch self {
        case .library: String(localized: "Library")
        case .bookText: shelfLocalized("Inside your books")
        case .hebrewBooks: String(localized: "HebrewBooks")
        case .catalogs: String(localized: "OPDS Catalogs")
        }
    }
}

enum LibrarySearchError: LocalizedError {
    case hebrewBooksNotInstalled, importerUnavailable, noSupportedDownload, bookNotFound

    var errorDescription: String? {
        switch self {
        case .hebrewBooksNotInstalled:
            shelfLocalized("Open HebrewBooks once in Sources to download its catalog.")
        case .importerUnavailable: String(localized: "The book importer is unavailable.")
        case .noSupportedDownload: String(localized: "This entry has no supported EPUB or PDF download.")
        case .bookNotFound: String(localized: "The book downloaded successfully but could not be opened.")
        }
    }
}

// MARK: - Catalogs

/// Asks a saved catalog. With a search of its own (OpenSearch, or a search link that is a
/// template) the catalog answers; without one, the books on its first page are matched here,
/// as the catalog's page does.
enum OPDSCatalogSearch {
    static func search(
        _ catalog: OPDSSavedCatalog, for query: String, limit: Int
    ) async throws -> [CatalogSearchMatch] {
        guard let root = URL(string: catalog.url) else { throw OPDSParserError.networkError(catalog.url) }
        let credentials = HomeCatalogStore.credentials(for: catalog)
        let client = OPDSClient(feedTimeout: 20)
        let feed = try await client.fetchFeed(url: root, credentials: credentials)
        var answer = feed
        var matchesHere = true
        if let template = try await template(in: feed, root: root, credentials: credentials),
           let url = url(from: template.text, query: query, base: template.base) {
            answer = try await client.fetchFeed(url: url, credentials: sameHost(url, root) ? credentials : nil)
            matchesHere = false
        }
        return answer.entries
            .filter { !$0.acquisitionLinks.isEmpty }
            .filter { entry in
                !matchesHere || entry.title.localizedCaseInsensitiveContains(query)
                    || entry.author?.localizedCaseInsensitiveContains(query) == true
            }
            .prefix(limit)
            .map {
                CatalogSearchMatch(id: catalog.id.uuidString + "|" + $0.id, catalogID: catalog.id,
                                   entry: $0, baseURL: answer.baseURL)
            }
    }

    private static func template(
        in feed: OPDSFeed, root: URL, credentials: OPDSCredentials?
    ) async throws -> (text: String, base: URL)? {
        let base = feed.baseURL ?? root
        if let link = feed.links.first(where: { $0.rel == "search" && $0.href.contains("{searchTerms}") }) {
            return (link.href, base)
        }
        guard let description = feed.searchURL, isWeb(description) else { return nil }
        var request = URLRequest(url: description, timeoutInterval: 20)
        // The catalog's password goes to the catalog's own host only.
        if let credentials, sameHost(description, root) {
            request.setValue(credentials.authHeaderValue, forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              data.count <= 256 * 1024, let text = OpenSearchTemplateParser.template(in: data) else { return nil }
        return (text, response.url ?? description)
    }

    /// Fills in the words and drops what else the template leaves optional.
    static func url(from template: String, query: String, base: URL) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let words = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        let filled = template
            .replacingOccurrences(of: #"\{searchTerms\??\}"#, with: words, options: .regularExpression)
            .replacingOccurrences(of: #"\{startPage\??\}|\{startIndex\??\}"#, with: "1", options: .regularExpression)
            .replacingOccurrences(of: #"\{[^}]*\}"#, with: "", options: .regularExpression)
        guard let url = URL(string: filled, relativeTo: base)?.absoluteURL, isWeb(url) else { return nil }
        return url
    }

    private static func isWeb(_ url: URL) -> Bool { ["http", "https"].contains(url.scheme?.lowercased() ?? "") }

    /// The same server, and no step down from an encrypted address.
    static func sameHost(_ url: URL, _ root: URL) -> Bool {
        url.host()?.lowercased() == root.host()?.lowercased() && url.port == root.port && url.scheme == root.scheme
    }
}

/// The Atom address in an OpenSearch description.
final class OpenSearchTemplateParser: NSObject, XMLParserDelegate {
    private var template: String?

    static func template(in data: Data) -> String? {
        let delegate = OpenSearchTemplateParser()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        parser.parse()
        return delegate.template
    }

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        guard template == nil, name.split(separator: ":").last == "Url",
              attributes["type"]?.contains("atom+xml") == true,
              let text = attributes["template"], text.contains("{searchTerms") else { return }
        template = text
    }
}

// MARK: - Opening a found book

/// Downloads and imports a found book, as the HebrewBooks and catalog pages do when one is
/// tapped there. A book that was not in the library is transient until it is saved.
@MainActor
struct LibrarySearchAcquisition {
    let importer: (any BookImporting)?
    let persistence: PersistenceActor?

    func acquire(_ book: HebrewBooksCatalogBook, keeps: Bool) async throws -> (book: LibraryBookItem, isTransient: Bool) {
        let file = try await HebrewBooksCatalogService.shared.downloadPDF(bookID: book.id)
        return try await bring(in: file, title: book.title, keeps: keeps)
    }

    func acquire(
        _ match: CatalogSearchMatch, from catalog: OPDSSavedCatalog, keeps: Bool
    ) async throws -> (book: LibraryBookItem, isTransient: Bool) {
        guard let link = match.bookLink,
              let url = link.resolvedHref(against: match.baseURL) else { throw LibrarySearchError.noSupportedDownload }
        let downloaded = try await OPDSClient().downloadBook(
            url: url, credentials: HomeCatalogStore.credentials(for: catalog))
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("vreader-search-\(UUID().uuidString)")
            .appendingPathExtension(CatalogSearchMatch.fileExtension(of: link))
        try FileManager.default.moveItem(at: downloaded, to: file)
        return try await bring(in: file, title: match.entry.title, keeps: keeps)
    }

    private func bring(
        in file: URL, title: String, keeps: Bool
    ) async throws -> (book: LibraryBookItem, isTransient: Bool) {
        defer { try? FileManager.default.removeItem(at: file) }
        guard let importer, let persistence else { throw LibrarySearchError.importerUnavailable }
        let known = try await persistence.fetchAllLibraryBooks()
        let result = try await importer.importFile(at: file, source: .localCopy, titleOverride: title)
        // An import of a book the library has renames it. The reader's own title stays.
        if result.isDuplicate, let before = known.first(where: { $0.fingerprintKey == result.fingerprintKey }),
           before.title != title {
            try await persistence.updateBookTitle(
                fingerprintKey: before.fingerprintKey, title: before.title, author: nil)
        }
        let books = try await persistence.fetchAllLibraryBooks()
        guard let book = books.first(where: { $0.fingerprintKey == result.fingerprintKey }) else {
            throw LibrarySearchError.bookNotFound
        }
        if keeps {
            CatalogTransientStore.unmark(book.fingerprintKey)
            NotificationCenter.default.post(
                name: .bookDidImport, object: nil, userInfo: ["fingerprintKey": book.fingerprintKey])
            return (book, false)
        }
        let isTransient = !result.isDuplicate
        if isTransient { CatalogTransientStore.mark(book.fingerprintKey) }
        return (book, isTransient)
    }
}
