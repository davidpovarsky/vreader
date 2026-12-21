import Foundation

/// What this conversation has been shown from the user's catalogs. Addresses and passwords stay
/// here: the model names an item by an ID, so it can only follow what a catalog itself offered.
@MainActor
final class NavonCatalogSession {
    enum Item {
        case folder(URL)
        case book(URL, fileExtension: String)
        case sourceBook(String)
        case chapter(ChapterInfo)
    }

    struct Entry {
        let id: String
        let catalog: String
        let title: String
        let item: Item
    }

    private var entries: [Entry] = []

    func remember(_ item: Item, title: String, catalog: String) -> String {
        let entry = Entry(id: UUID().uuidString, catalog: catalog, title: title, item: item)
        entries.append(entry)
        entries.removeFirst(max(0, entries.count - 2_000))
        return entry.id
    }

    func entry(_ id: String?) -> Entry? { entries.last { $0.id == id } }
}

/// OPDS catalogs and book sources, on their own clients. No screen is involved.
@MainActor
struct NavonCatalogTools {
    let library: PersistenceActor
    let session: NavonCatalogSession
    var loadCatalogs: () -> [OPDSSavedCatalog] = { HomeCatalogStore.loadCatalogs() }
    var client = OPDSClient(feedTimeout: 20, downloadTimeout: 600)
    var fetchPage: @Sendable (URL, [String: String]?) async throws -> String = { url, headers in
        try await BookSourceHTTPClient(timeout: 20).fetchPage(url: url, headers: headers)
    }

    private static let sourcePrefix = "source:"

    func list() async throws -> ToolResult {
        var rows = loadCatalogs().map {
            ["catalog_id": $0.id.uuidString, "name": ToolResultText.oneLine($0.name, maxChars: 120),
             "kind": "OPDS catalog"]
        }
        for source in await sources() {
            rows.append(["catalog_id": Self.sourcePrefix + source.sourceURL,
                         "name": ToolResultText.oneLine(source.sourceName, maxChars: 120),
                         "kind": "book source, needs a query"])
        }
        guard !rows.isEmpty else { return NavonToolRunner.done("The user has no catalogs or book sources yet.") }
        return AIReaderToolOutput.boundedResult(try AIReaderToolOutput.encode(rows), maxBytes: NavonToolRunner.maxBytes)
    }

    func browse(_ input: JSONValue) async throws -> ToolResult {
        guard let id = input["catalog_id"]?.stringValue else { throw unavailable }
        let query = input["query"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let chosen = input["item_id"]?.stringValue
        let entry = session.entry(chosen)
        guard chosen == nil || entry?.catalog == id else { throw gone }
        let rows: [[String: String]]
        do {
            rows = id.hasPrefix(Self.sourcePrefix)
                ? try await browseSource(id, item: entry?.item, query: query)
                : try await browseOPDS(id, item: entry?.item, query: query)
        } catch let failure as NavonToolRunner.Failure {
            throw failure
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw NavonToolRunner.Failure.message("The catalog did not answer. Try again later.")
        }
        guard !rows.isEmpty else { return NavonToolRunner.done("Nothing was found there.") }
        return AIReaderToolOutput.boundedResult(try AIReaderToolOutput.encode(rows), maxBytes: NavonToolRunner.maxBytes)
    }

    func add(_ input: JSONValue) async throws -> ToolResult {
        guard let entry = session.entry(input["item_id"]?.stringValue) else { throw gone }
        // The user approves the title, so it must be the one this item has.
        guard input["title"]?.stringValue == entry.title else {
            throw NavonToolRunner.Failure.message("That item is called “\(entry.title)”. Use its exact title.")
        }
        switch entry.item {
        case .book(let url, let ext):
            guard let catalog = loadCatalogs().first(where: { $0.id.uuidString == entry.catalog }) else { throw unavailable }
            let credentials = Self.credentials(for: url, of: catalog)
            let client = client
            return await NavonDownloads.shared.add(key: url.absoluteString, title: entry.title, library: library) {
                let file = try await client.downloadBook(url: url, credentials: credentials)
                let target = try NavonFileTools.temporaryFile(named: "book.\(ext)")
                try FileManager.default.moveItem(at: file, to: target)
                return target
            }
        case .chapter(let chapter):
            guard let source = await source(entry.catalog) else { throw unavailable }
            let pipeline = BookSourcePipeline(fetchHTML: fetchPage)
            return await NavonDownloads.shared.add(key: chapter.url, title: entry.title, library: library) {
                let text = try await pipeline.chapterContent(source: source, chapterUrl: chapter.url)
                let target = try NavonFileTools.temporaryFile(named: "chapter.txt")
                try Data("\(chapter.name)\n\n\(text)\n".utf8).write(to: target, options: .atomic)
                return target
            }
        case .folder, .sourceBook:
            throw NavonToolRunner.Failure.message("That is a list, not a book. Open it to see what is inside.")
        }
    }

    // MARK: OPDS

    private func browseOPDS(_ id: String, item: NavonCatalogSession.Item?, query: String)
        async throws -> [[String: String]] {
        guard let catalog = loadCatalogs().first(where: { $0.id.uuidString == id }) else { throw unavailable }
        let address: URL?
        switch item {
        case nil: address = Self.home(of: catalog)
        case .folder(let url): address = url
        default: throw NavonToolRunner.Failure.message("That is a book. Add it to the library to read it.")
        }
        guard let address, Self.isWeb(address) else { throw unavailable }
        let feed = try await client.fetchFeed(url: address, credentials: Self.credentials(for: address, of: catalog))
        let entries = feed.entries.filter { entry in
            query.isEmpty || [entry.title, entry.author ?? "", entry.summary ?? ""].contains {
                $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        var rows: [[String: String]] = []
        for entry in entries.prefix(30) {
            let title = ToolResultText.oneLine(entry.title, maxChars: 160)
            if let book = Self.book(in: entry, base: feed.baseURL) {
                let item = NavonCatalogSession.Item.book(book.url, fileExtension: book.ext)
                rows.append(["item_id": session.remember(item, title: title, catalog: id), "title": title,
                             "author": ToolResultText.oneLine(entry.author ?? "", maxChars: 80),
                             "kind": "book", "format": book.ext])
            } else if entry.acquisitionLinks.isEmpty, let url = entry.navigationURL(against: feed.baseURL), Self.isWeb(url) {
                rows.append(["item_id": session.remember(.folder(url), title: title, catalog: id),
                             "title": title, "kind": "folder"])
            }
        }
        if let next = feed.nextPageURL, Self.isWeb(next) {
            rows.append(["item_id": session.remember(.folder(next), title: "Next page", catalog: id),
                         "title": "Next page", "kind": "folder"])
        }
        return rows
    }

    /// The first file the importer takes, of those free to download.
    static func book(in entry: OPDSEntry, base: URL?) -> (url: URL, ext: String)? {
        for wanted in ["epub", "pdf", "mobi", "azw3", "txt"] {
            for link in entry.acquisitionLinks {
                let relation = link.rel ?? ""
                let isRestricted = ["/buy", "/borrow", "/subscribe", "/sample"].contains { relation.hasSuffix($0) }
                guard !isRestricted, let url = link.resolvedHref(against: base), isWeb(url),
                      fileExtension(link, url: url) == wanted else { continue }
                return (url, wanted)
            }
        }
        return nil
    }

    private static func fileExtension(_ link: OPDSLink, url: URL) -> String? {
        if let label = link.formatLabel { return label.lowercased() }
        if link.type?.hasPrefix("text/plain") == true { return "txt" }
        return BookFormat.isSupportedExtension(url.pathExtension) ? url.pathExtension.lowercased() : nil
    }

    private static func home(of catalog: OPDSSavedCatalog) -> URL? {
        URL(string: catalog.url.contains("://") ? catalog.url : "https://" + catalog.url)
    }

    /// The password goes only to the catalog's own site.
    static func credentials(for url: URL, of catalog: OPDSSavedCatalog) -> OPDSCredentials? {
        guard let home = home(of: catalog), home.scheme?.lowercased() == url.scheme?.lowercased(),
              home.host()?.lowercased() == url.host()?.lowercased(), home.port == url.port else { return nil }
        return HomeCatalogStore.credentials(for: catalog)
    }

    private static func isWeb(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") && url.host()?.isEmpty == false
    }

    // MARK: Book sources

    private func browseSource(_ id: String, item: NavonCatalogSession.Item?, query: String)
        async throws -> [[String: String]] {
        guard let source = await source(id) else { throw unavailable }
        let pipeline = BookSourcePipeline(fetchHTML: fetchPage)
        var rows: [[String: String]] = []
        switch item {
        case .sourceBook(let address):
            let detail = try await pipeline.bookInfo(source: source, bookUrl: address)
            let chapters = try await pipeline.chapters(source: source, tocUrl: detail.tocUrl ?? address)
            for chapter in chapters.filter({ query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }).prefix(60) {
                let title = ToolResultText.oneLine(chapter.name, maxChars: 160)
                rows.append(["item_id": session.remember(.chapter(chapter), title: title, catalog: id),
                             "title": title, "kind": "chapter"])
            }
        case nil:
            guard !query.isEmpty else { throw NavonToolRunner.Failure.message("A book source needs a query.") }
            for found in try await pipeline.search(source: source, keyword: query).prefix(30) {
                guard let address = found.bookUrl, let name = found.name else { continue }
                let title = ToolResultText.oneLine(name, maxChars: 160)
                rows.append(["item_id": session.remember(.sourceBook(address), title: title, catalog: id), "title": title,
                             "author": ToolResultText.oneLine(found.author ?? "", maxChars: 80),
                             "kind": "book with chapters"])
            }
        default: throw NavonToolRunner.Failure.message("That is a chapter. Add it to the library to read it.")
        }
        return rows
    }

    private func sources() async -> [BackupBookSource] {
        await library.fetchAllBackupBookSources()
            .filter { $0.enabled && $0.sourceType == 0 && $0.ruleSearchData != nil }
    }

    private func source(_ id: String) async -> BookSourceSnapshot? {
        guard let row = await sources().first(where: { Self.sourcePrefix + $0.sourceURL == id }) else { return nil }
        func rule<Rule: Decodable>(_ data: Data?) -> Rule? {
            data.flatMap { try? JSONDecoder().decode(Rule.self, from: $0) }
        }
        return BookSourceSnapshot(
            sourceURL: row.sourceURL, sourceName: row.sourceName, searchURL: row.searchURL, header: row.header,
            ruleSearch: rule(row.ruleSearchData), ruleBookInfo: rule(row.ruleBookInfoData),
            ruleToc: rule(row.ruleTocData), ruleContent: rule(row.ruleContentData))
    }

    private var gone: NavonToolRunner.Failure { .message("That item is no longer known. Open the catalog again.") }
    private var unavailable: NavonToolRunner.Failure { .message("That catalog is not available. List the catalogs again.") }
}
