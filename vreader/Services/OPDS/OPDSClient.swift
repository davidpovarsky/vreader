// Purpose: HTTP client for fetching OPDS 1.2 catalog feeds and downloading books.
// Uses URLSession for networking. Supports basic auth for private catalogs.
//
// Key decisions:
// - Async/await API with Swift concurrency.
// - Basic auth via Authorization header (not URL-embedded credentials), and Basic or Digest
//   challenges, only at the saved catalog's own origin (OriginBoundRequests.swift).
// - Download saves to temp directory; caller moves to final location.
// - Timeout configurable (default 30s for feeds, 120s for downloads).
//
// @coordinates-with: OPDSParser.swift, OPDSModels.swift, BookImporter.swift

import Foundation

/// HTTP client for OPDS catalog operations.
final class OPDSClient: Sendable {

    private let session: URLSession
    private let feedTimeout: TimeInterval
    private let downloadTimeout: TimeInterval

    init(
        session: URLSession = .shared,
        feedTimeout: TimeInterval = 30,
        downloadTimeout: TimeInterval = 120
    ) {
        self.session = session
        self.feedTimeout = feedTimeout
        self.downloadTimeout = downloadTimeout
    }

    // MARK: - Fetch Feed

    /// Fetches and parses an OPDS feed from the given URL.
    ///
    /// - Parameters:
    ///   - url: The feed URL.
    ///   - credentials: Optional basic auth credentials.
    /// - Returns: Parsed OPDSFeed.
    /// - Throws: OPDSParserError for network or parsing failures.
    func fetchFeed(
        url: URL,
        credentials: OPDSCredentials? = nil
    ) async throws -> OPDSFeed {
        var request = URLRequest(url: url, timeoutInterval: feedTimeout)
        request.setValue("application/atom+xml;q=0.9, application/xml;q=0.8, */*;q=0.1",
                         forHTTPHeaderField: "Accept")

        let authorizer = OriginBoundAuthorizer(credentials: credentials)
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: authorizer.authorized(request), delegate: authorizer)
        } catch {
            throw OPDSParserError.networkError(error.localizedDescription)
        }
        try Self.validate(response, credentials: credentials)

        return try OPDSParser.parse(data: data, baseURL: response.url ?? url)
    }

    // MARK: - Download Book

    /// Downloads a book from the given URL to a temporary file.
    ///
    /// - Parameters:
    ///   - url: The acquisition URL.
    ///   - credentials: Optional basic auth credentials.
    /// - Returns: URL to the downloaded temporary file.
    /// - Throws: OPDSParserError for network failures.
    func downloadBook(
        url: URL,
        credentials: OPDSCredentials? = nil
    ) async throws -> URL {
        let request = URLRequest(url: url, timeoutInterval: downloadTimeout)
        let authorizer = OriginBoundAuthorizer(credentials: credentials)
        let (tempURL, response): (URL, URLResponse)
        do {
            (tempURL, response) = try await session.download(for: authorizer.authorized(request), delegate: authorizer)
        } catch {
            throw OPDSParserError.networkError(error.localizedDescription)
        }
        do {
            try Self.validate(response, credentials: credentials)
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            throw error
        }
        return tempURL
    }

    // MARK: - Cover

    /// Fetches a cover's bytes.
    func fetchCover(url: URL, credentials: OPDSCredentials? = nil) async throws -> Data {
        let authorizer = OriginBoundAuthorizer(credentials: credentials)
        let request = URLRequest(url: url, timeoutInterval: feedTimeout)
        let (data, response) = try await session.data(for: authorizer.authorized(request), delegate: authorizer)
        try Self.validate(response, credentials: credentials)
        return data
    }

    /// A refusal says whose it is, and whether the catalog's password was kept back from it.
    private static func validate(_ response: URLResponse, credentials: OPDSCredentials?) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        guard http.statusCode == 401 || http.statusCode == 403 else {
            throw OPDSParserError.httpError(http.statusCode)
        }
        let withheld = credentials != nil && credentials?.authorization(for: http.url) == nil
        throw OPDSParserError.accessRefused(host: http.url?.host() ?? "", credentialsWithheld: withheld)
    }
}

// MARK: - Credentials

/// A catalog's name and password, tied to the origin they were saved for.
struct OPDSCredentials: Sendable {
    let username: String
    let password: String
    let origin: WebOrigin

    /// Nil when the catalog's own address is no web address: there is nowhere to send them.
    init?(username: String, password: String, catalogURL: URL?) {
        guard let origin = WebOrigin(catalogURL) else { return nil }
        self.username = username
        self.password = password
        self.origin = origin
    }

    /// The header for an address at the catalog's origin; nil for any other.
    func authorization(for url: URL?) -> String? {
        WebOrigin(url) == origin ? authHeaderValue : nil
    }

    var authHeaderValue: String {
        let cred = "\(username):\(password)"
        let encoded = Data(cred.utf8).base64EncodedString()
        return "Basic \(encoded)"
    }
}
