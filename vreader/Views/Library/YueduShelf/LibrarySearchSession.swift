// The host's side of the search page: what upstream's SearchAggregator, LibrarySearchModel and
// UnifiedSearchModel are to its book sources, this is to the text of the reader's own books,
// HebrewBooks and the saved OPDS catalogs; the enabled book sources are asked together by
// `BookSourceSearchRun`, as upstream's SearchAggregator asks them. It calls the services the app
// already has; it holds no index and stores nothing. Titles and authors in the library are matched as you type, by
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

    /// A book source's key in the scope; the sources are asked by `BookSourceSearchRun`.
    static func sourceKey(_ sourceURL: String) -> String { "source:" + sourceURL }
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

    /// A source added later is among all of them.
    func resolved(sources: [BookSourceSnapshot]) -> [BookSourceSnapshot] {
        guard let chosen else { return sources }
        return sources.filter { chosen.contains(LibrarySearchPlace.sourceKey($0.sourceURL)) }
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
    let item: OPDSBookItem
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
    private var placeTotal = 0
    private var remaining: [LibrarySearchPlace] = []
    /// The book sources, asked together.
    let sources: BookSourceSearchRun
    /// The kind chip's choice; nil lists every kind. Kept while the window lives.
    var kindFilter: LibrarySearchKind?

    @ObservationIgnored private var tasks: [LibrarySearchPlace: Task<Void, Never>] = [:]
    @ObservationIgnored private var books: [LibraryBookItem] = []
    @ObservationIgnored private var catalogs: [OPDSSavedCatalog] = []

    nonisolated static let resultLimit = 60

    init(sources: BookSourceSearchRun = BookSourceSearchRun()) {
        self.sources = sources
    }

    var isInProgress: Bool { !remaining.isEmpty || sources.isInProgress }
    var isSearching: Bool { isInProgress && !isPaused }
    var total: Int { placeTotal + sources.total }
    var completed: Int { placeTotal - remaining.count + sources.completed }
    /// Places and sources that could not answer, timed out included.
    var failedCount: Int { failures.count + sources.failed }
    var timedOutCount: Int { sources.timedOut }

    /// Nothing is sent anywhere before this: the keyboard's Search.
    func start(
        _ query: String, places: [LibrarySearchPlace], books: [LibraryBookItem], catalogs: [OPDSSavedCatalog],
        sources bookSources: [BookSourceSnapshot] = []
    ) {
        clear()
        submittedQuery = query
        self.books = books
        self.catalogs = catalogs
        remaining = places
        placeTotal = places.count
        run()
        sources.start(query, sources: bookSources)
    }

    /// Stops the places still being asked; `resume()` asks them again.
    func pause() {
        guard isInProgress else { return }
        isPaused = true
        cancelTasks()
        sources.pause()
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        run()
        sources.resume()
    }

    /// Asks nothing more, as when the words change; what was found stays until the next search.
    func stop() {
        cancelTasks()
        remaining = []
        isPaused = false
        sources.stop()
    }

    func clear() {
        sources.clear()
        cancelTasks()
        submittedQuery = ""
        textMatches = []
        unindexedBookCount = 0
        hebrewBooks = []
        catalogMatches = [:]
        failures = []
        isPaused = false
        remaining = []
        placeTotal = 0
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
    case library, bookText, bookSources, hebrewBooks, catalogs

    var title: String {
        switch self {
        case .library: String(localized: "Library")
        case .bookText: shelfLocalized("Inside your books")
        case .bookSources: String(localized: "Book Sources")
        case .hebrewBooks: String(localized: "HebrewBooks")
        case .catalogs: String(localized: "OPDS Catalogs")
        }
    }
}

enum LibrarySearchError: LocalizedError {
    case hebrewBooksNotInstalled

    var errorDescription: String? { shelfLocalized("Open HebrewBooks once in Sources to download its catalog.") }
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
            answer = try await client.fetchFeed(url: url, credentials: credentials)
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
                                   item: OPDSBookItem(entry: $0, baseURL: answer.baseURL))
            }
    }

    private static func template(
        in feed: OPDSFeed, root: URL, credentials: OPDSCredentials?
    ) async throws -> (text: String, base: URL)? {
        let base = feed.baseURL ?? root
        if let link = feed.links.first(where: { $0.rel == "search" && $0.href.contains("{searchTerms}") }) {
            return (link.href, base)
        }
        guard let description = feed.searchURL, description.isWebAddress else { return nil }
        // The catalog's password goes to the catalog's own origin only, redirects included.
        let authorizer = OriginBoundAuthorizer(credentials: credentials)
        let request = authorizer.authorized(URLRequest(url: description, timeoutInterval: 20))
        let (data, response) = try await URLSession.shared.data(for: request, delegate: authorizer)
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
        guard let url = URL(string: filled, relativeTo: base)?.absoluteURL, url.isWebAddress else { return nil }
        return url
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
