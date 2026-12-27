// Purpose: Data models for OPDS 1.2 catalog feeds.
// Defines Feed, Entry, Link, and supporting types for Atom XML feeds
// with OPDS-specific link relations.
//
// Key decisions:
// - Value types (structs) for immutability and Sendable compliance.
// - Link.rel uses raw strings matching OPDS 1.2 spec URIs.
// - Feed.kind inferred from entry link relations (navigation vs acquisition).
// - Pagination history belongs to the loaded feed, not the saved catalog.
//
// @coordinates-with: OPDSParser.swift, OPDSClient.swift, OPDSFeedView.swift

import Foundation

// MARK: - Feed

/// An OPDS catalog feed parsed from Atom XML.
struct OPDSFeed: Sendable, Equatable {
    /// Feed title from `<title>`.
    let title: String

    /// Feed ID from `<id>`.
    let id: String

    /// Feed-level links (self, next, search, etc.).
    let links: [OPDSLink]

    /// Entries in this feed.
    let entries: [OPDSEntry]

    /// The URL of the most recently loaded page.
    let baseURL: URL?

    private var loadedPages = Set<URL>()

    init(title: String, id: String, links: [OPDSLink], entries: [OPDSEntry], baseURL: URL?) {
        self.title = title
        self.id = id
        self.links = links
        self.entries = entries
        self.baseURL = baseURL
        if let baseURL { recordPage(baseURL) }
    }

    // Fragments stay on the client. Query parameters can identify distinct pages.
    private static func pageKey(_ url: URL) -> URL {
        var parts = URLComponents(url: url.standardized, resolvingAgainstBaseURL: true)
        parts?.fragment = nil
        return parts?.url ?? url
    }

    fileprivate mutating func recordPage(_ url: URL) {
        loadedPages.insert(Self.pageKey(url))
    }

    /// Whether this is a navigation or acquisition feed.
    var kind: OPDSFeedKind {
        // A feed is "acquisition" if any entry has an acquisition link.
        // Otherwise it's navigation.
        let hasAcquisition = entries.contains { entry in
            entry.links.contains { $0.isAcquisition }
        }
        return hasAcquisition ? .acquisition : .navigation
    }

    /// Stop when the next link points to this page or an earlier one.
    var nextPageURL: URL? {
        guard let next = links.first(where: { $0.rel == "next" })?.resolvedHref(against: baseURL),
              !loadedPages.contains(Self.pageKey(next)) else { return nil }
        return next
    }

    /// OpenSearch description URL, if present.
    var searchURL: URL? {
        links.first { $0.rel == "search" && $0.type?.contains("opensearchdescription") == true }?
            .resolvedHref(against: baseURL)
    }

    func appending(_ page: OPDSFeed) -> OPDSFeed {
        var combined = OPDSFeed(
            title: title,
            id: id,
            links: page.links,
            entries: Self.deduplicated(entries + page.entries),
            baseURL: page.baseURL
        )
        combined.loadedPages = loadedPages.union(page.loadedPages)
        return combined
    }

    /// Deduplicated entries (by id). First occurrence wins.
    static func deduplicated(_ entries: [OPDSEntry]) -> [OPDSEntry] {
        var seen = Set<String>()
        return entries.filter { entry in
            guard !seen.contains(entry.id) else { return false }
            seen.insert(entry.id)
            return true
        }
    }
}

/// Kind of OPDS feed.
enum OPDSFeedKind: String, Sendable, Equatable {
    case navigation
    case acquisition
}

// MARK: - Feed loading

/// Keeps the last successful feed available while a next-page request is retried.
struct OPDSFeedLoadState {
    struct Request: Equatable {
        fileprivate let id = UUID()
        let url: URL
        let appends: Bool
    }

    private(set) var feed: OPDSFeed?
    private(set) var errorMessage: String?
    private(set) var nextPageError: String?
    private var activeRequest: Request?

    var isLoading: Bool { activeRequest != nil }

    mutating func start(url: URL, append: Bool) -> Request? {
        guard !append || (!isLoading && feed?.nextPageURL == url) else { return nil }
        let request = Request(url: url, appends: append)
        activeRequest = request
        errorMessage = nil
        nextPageError = nil
        return request
    }

    mutating func finish(_ request: Request, result: Result<OPDSFeed, Error>) {
        guard activeRequest == request else { return }
        activeRequest = nil

        switch result {
        case .success(var page):
            // A redirect can give the response a different base URL.
            page.recordPage(request.url)
            feed = request.appends ? (feed?.appending(page) ?? page) : page
        case .failure(let error):
            if request.appends {
                nextPageError = error.localizedDescription
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Entry

/// A single entry in an OPDS feed (a book or a navigation category).
struct OPDSEntry: Sendable, Equatable {
    /// Entry title from `<title>`.
    let title: String

    /// Entry ID from `<id>`.
    let id: String

    /// Author name from `<author><name>`.
    let author: String?

    /// Summary/description from `<summary>` or `<content>`.
    let summary: String?

    /// Last updated from `<updated>`.
    let updated: String?

    /// Links associated with this entry.
    let links: [OPDSLink]

    /// Cover image URL (from link with rel containing "image" or "thumbnail").
    func coverURL(against baseURL: URL?) -> URL? {
        let imageLink = links.first {
            $0.rel?.contains("http://opds-spec.org/image") == true ||
            $0.rel?.contains("http://opds-spec.org/image/thumbnail") == true
        }
        return imageLink?.resolvedHref(against: baseURL)
    }

    /// Acquisition links (download links for the book).
    var acquisitionLinks: [OPDSLink] {
        links.filter { $0.isAcquisition }
    }

    /// Navigation link (for browsing into subcategories).
    func navigationURL(against baseURL: URL?) -> URL? {
        let navLink = links.first {
            $0.rel == nil ||
            $0.rel == "subsection" ||
            $0.rel == "http://opds-spec.org/sort/popular" ||
            $0.rel == "http://opds-spec.org/sort/new" ||
            ($0.type?.contains("atom+xml") == true && !$0.isAcquisition)
        }
        return navLink?.resolvedHref(against: baseURL)
    }
}

// MARK: - Link

/// A link element from an OPDS feed.
struct OPDSLink: Sendable, Equatable {
    /// Link relation (rel attribute).
    let rel: String?

    /// Link href (may be relative).
    let href: String

    /// MIME type of the linked resource.
    let type: String?

    /// Title attribute, if present.
    let title: String?

    /// The page that supplied this link, even after its entry is appended to another page.
    let sourceURL: URL?

    init(rel: String?, href: String, type: String?, title: String?, sourceURL: URL? = nil) {
        self.rel = rel
        self.href = href
        self.type = type
        self.title = title
        self.sourceURL = sourceURL
    }

    /// Whether this is an acquisition (download) link.
    var isAcquisition: Bool {
        guard let rel = rel else { return false }
        return rel.hasPrefix("http://opds-spec.org/acquisition")
    }

    /// Human-readable format label derived from MIME type.
    var formatLabel: String? {
        guard let type = type else { return nil }
        if type.contains("epub") { return "EPUB" }
        if type.contains("pdf") { return "PDF" }
        if type.contains("mobi") || type.contains("x-mobipocket") { return "MOBI" }
        return nil
    }

    /// Resolves the href against a base URL. Returns nil if both href and base are invalid.
    func resolvedHref(against baseURL: URL?) -> URL? {
        if let absolute = URL(string: href), absolute.scheme != nil {
            return absolute
        }
        guard let base = sourceURL ?? baseURL else {
            return URL(string: href)
        }
        return URL(string: href, relativeTo: base)?.absoluteURL
    }
}

// MARK: - Saved Catalog

/// A saved OPDS catalog server entry.
struct OPDSSavedCatalog: Codable, Sendable, Equatable, Identifiable {
    let id: UUID
    var name: String
    var url: String
    var username: String?
    var password: String?

    init(id: UUID = UUID(), name: String, url: String, username: String? = nil, password: String? = nil) {
        self.id = id
        self.name = name
        self.url = url
        self.username = username
        self.password = password
    }
}

// MARK: - Parser Errors

/// Errors from OPDS feed parsing.
enum OPDSParserError: Error, Sendable, Equatable, LocalizedError {
    case invalidXML(String)
    case emptyData
    case networkError(String)
    case httpError(Int)
    /// 401 or 403. `credentialsWithheld`: the refusing server is not the catalog's own.
    case accessRefused(host: String, credentialsWithheld: Bool)
    case invalidURL(String)

    var errorDescription: String? {
        switch self {
        case .invalidXML(let detail):
            return String(localized: "Failed to parse OPDS feed: \(detail)")
        case .emptyData:
            return String(localized: "The server returned an empty response.")
        case .networkError(let detail):
            return String(localized: "Network error: \(detail)")
        case .httpError(let code):
            return String(localized: "Server returned HTTP \(code).")
        case .accessRefused(let host, true):
            return String(localized: "\(host) refused access. It is not the catalog’s own server, so the catalog’s user name and password were not sent to it.")
        case .accessRefused(let host, false):
            return String(localized: "\(host) refused access. Check the catalog’s user name and password.")
        case .invalidURL(let url):
            return String(localized: "Invalid catalog URL: \(url)")
        }
    }
}
