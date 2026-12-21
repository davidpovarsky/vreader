import Foundation
import Testing
@testable import vreader

/// Answers from a script keyed by address, and records what each request carried. Every test has
/// its own hosts, so tests never see each other's requests.
private final class OriginStubProtocol: URLProtocol, @unchecked Sendable {
    enum Answer: Sendable {
        case body(String)
        case status(Int)
        case redirect(String)
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var answers: [String: Answer] = [:]
    nonisolated(unsafe) private static var seen: [URLRequest] = []

    static func script(_ entries: [String: Answer]) {
        lock.withLock { answers.merge(entries) { $1 } }
    }

    static func requests(to address: String) -> [URLRequest] {
        lock.withLock { seen.filter { $0.url?.absoluteString == address } }
    }

    static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OriginStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let answer = Self.lock.withLock {
            Self.seen.append(request)
            return Self.answers[url.absoluteString] ?? .status(404)
        }
        func respond(_ status: Int, _ headers: [String: String] = [:]) -> HTTPURLResponse {
            HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        }
        switch answer {
        case .body(let text):
            client?.urlProtocol(self, didReceive: respond(200), cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(text.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case .status(let status):
            client?.urlProtocol(self, didReceive: respond(status), cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        case .redirect(let target):
            // The worst case: every header copied to the new address.
            var next = request
            next.url = URL(string: target)
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: respond(302, ["Location": target]))
        }
    }
}

@Suite("Secrets stay at their origin")
struct OriginBoundRequestsTests {
    private static let feed = """
    <?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom"><title>T</title><id>i</id></feed>
    """

    private func credentials(_ catalog: String) throws -> OPDSCredentials {
        try #require(OPDSCredentials(username: "u", password: "p", catalogURL: URL(string: catalog)))
    }

    private func authorization(_ address: String) throws -> String? {
        let requests = OriginStubProtocol.requests(to: address)
        try #require(requests.count == 1)
        return requests[0].value(forHTTPHeaderField: "Authorization")
    }

    private var client: OPDSClient { OPDSClient(session: OriginStubProtocol.session) }

    // MARK: Origins

    @Test func anOriginIsSchemeHostAndPort() {
        let origin = WebOrigin(URL(string: "https://Books.example/opds"))
        #expect(origin != nil)
        #expect(origin == WebOrigin(URL(string: "https://books.example:443/other?x#y")))
        #expect(origin == WebOrigin(URL(string: "https://books.example./")))
        for other in ["http://books.example/", "http://books.example:443/", "https://books.example:8443/",
                      "https://cdn.books.example/", "https://example/", "https://books.example.evil.test/"] {
            #expect(origin != WebOrigin(URL(string: other)), "\(other)")
        }
        #expect(WebOrigin(URL(string: "file:///etc/hosts")) == nil)
        #expect(WebOrigin(URL(string: "/relative")) == nil)
        #expect(WebOrigin(URL(string: "https://books.example@evil.test/")) == WebOrigin(URL(string: "https://evil.test/")))
    }

    // MARK: Catalogs

    @Test func feedsDownloadsAndCoversAtTheCatalogsOriginAreAuthorized() async throws {
        let base = "https://same.test/opds"
        OriginStubProtocol.script([base + "/2": .body(Self.feed), base + "/b.epub": .body("b"), base + "/c.png": .body("c")])
        let credentials = try credentials(base)
        _ = try await client.fetchFeed(url: URL(string: base + "/2")!, credentials: credentials)
        let file = try await client.downloadBook(url: URL(string: base + "/b.epub")!, credentials: credentials)
        try? FileManager.default.removeItem(at: file)
        _ = try await client.fetchCover(url: URL(string: base + "/c.png")!, credentials: credentials)
        for path in ["/2", "/b.epub", "/c.png"] {
            let sent = try authorization(base + path)
            #expect(sent == "Basic dTpw", "\(path)")
        }
    }

    @Test func otherOriginsGetNothingAndStillAnswer() async throws {
        let credentials = try credentials("https://own.test/opds")
        let addresses = ["https://elsewhere.test/", "https://own.test:8443/", "http://own.test/", "https://cdn.own.test/"]
        for address in addresses {
            OriginStubProtocol.script([address + "f": .body(Self.feed), address + "b": .body("b"), address + "c": .body("c")])
            _ = try await client.fetchFeed(url: URL(string: address + "f")!, credentials: credentials)
            let file = try await client.downloadBook(url: URL(string: address + "b")!, credentials: credentials)
            let downloaded = try Data(contentsOf: file)
            #expect(downloaded == Data("b".utf8))
            try? FileManager.default.removeItem(at: file)
            _ = try await client.fetchCover(url: URL(string: address + "c")!, credentials: credentials)
            for path in ["f", "b", "c"] {
                let sent = try authorization(address + path)
                #expect(sent == nil, "\(address + path)")
            }
        }
    }

    @Test func aRedirectWithinTheOriginKeepsTheCredentials() async throws {
        OriginStubProtocol.script(["https://moved.test/a": .redirect("https://moved.test/b"),
                                   "https://moved.test/b": .body(Self.feed)])
        let credentials = try credentials("https://moved.test/a")
        _ = try await client.fetchFeed(url: URL(string: "https://moved.test/a")!, credentials: credentials)
        let sent = try authorization("https://moved.test/b")
        #expect(sent == "Basic dTpw")
    }

    @Test(arguments: ["https://redirect-target.test/b", "http://redirect.test/b", "https://redirect.test:444/b"])
    func aRedirectElsewhereLosesThem(target: String) async throws {
        let start = "https://redirect.test/from/" + String(target.count) + (target.hasPrefix("http:") ? "p" : "s")
        OriginStubProtocol.script([start: .redirect(target), target: .body("b")])
        let credentials = try credentials("https://redirect.test/")
        let file = try await client.downloadBook(url: URL(string: start)!, credentials: credentials)
        try? FileManager.default.removeItem(at: file)
        let first = try authorization(start)
        let second = try authorization(target)
        #expect(first == "Basic dTpw")
        #expect(second == nil)
    }

    @Test func aRedirectBackHomeIsAuthorizedAgain() async throws {
        OriginStubProtocol.script(["https://home.test/a": .redirect("https://away.test/b"),
                                   "https://away.test/b": .redirect("https://home.test/c"),
                                   "https://home.test/c": .body(Self.feed)])
        let credentials = try credentials("https://home.test/")
        _ = try await client.fetchFeed(url: URL(string: "https://home.test/a")!, credentials: credentials)
        let away = try authorization("https://away.test/b")
        let home = try authorization("https://home.test/c")
        #expect(away == nil)
        #expect(home == "Basic dTpw")
    }

    @Test func aRefusalSaysWhetherThePasswordWasSent() async throws {
        OriginStubProtocol.script(["https://refuse.test/b": .status(401), "https://refuse-cdn.test/b": .status(403)])
        let credentials = try credentials("https://refuse.test/")
        await #expect(throws: OPDSParserError.accessRefused(host: "refuse.test", credentialsWithheld: false)) {
            _ = try await client.downloadBook(url: URL(string: "https://refuse.test/b")!, credentials: credentials)
        }
        await #expect(throws: OPDSParserError.accessRefused(host: "refuse-cdn.test", credentialsWithheld: true)) {
            _ = try await client.downloadBook(url: URL(string: "https://refuse-cdn.test/b")!, credentials: credentials)
        }
    }

    // MARK: Challenges

    @Test(arguments: [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest])
    func challengesAreAnsweredOnlyAtTheOrigin(method: String) throws {
        let authorizer = OriginBoundAuthorizer(credentials: try credentials("https://ask.test/opds"))
        func space(_ host: String, _ port: Int, _ scheme: String) -> URLProtectionSpace {
            URLProtectionSpace(host: host, port: port, protocol: scheme, realm: "r", authenticationMethod: method)
        }
        let own = authorizer.credential(for: space("ask.test", 443, "https"), previousFailures: 0)
        #expect(own?.user == "u")
        #expect(own?.persistence == URLCredential.Persistence.none)
        #expect(authorizer.credential(for: space("ask.test", 443, "https"), previousFailures: 1) == nil)
        #expect(authorizer.credential(for: space("ask.test", 80, "http"), previousFailures: 0) == nil)
        #expect(authorizer.credential(for: space("ask.test", 8443, "https"), previousFailures: 0) == nil)
        #expect(authorizer.credential(for: space("other.test", 443, "https"), previousFailures: 0) == nil)
        let proxy = URLProtectionSpace(proxyHost: "ask.test", port: 443, type: NSURLProtectionSpaceHTTPSProxy,
                                       realm: "r", authenticationMethod: method)
        #expect(authorizer.credential(for: proxy, previousFailures: 0) == nil)
        #expect(OriginBoundAuthorizer(credentials: nil)
            .credential(for: space("ask.test", 443, "https"), previousFailures: 0) == nil)
    }

    // MARK: Book sources

    private let source = BookSourceSnapshot(
        sourceURL: "https://site.test/books", sourceName: "Site", searchURL: "https://api.site.test/s?q={{key}}",
        header: #"{"User-Agent":"UA","cookie":"c=1","Authorization":"Bearer t","X-Site-Key":"k"}"#)

    @Test func aSourcesSecretsGoOnlyToItsOwnOrigins() throws {
        for own in ["https://site.test/book/1", "https://api.site.test/s?q=x"] {
            let url = try #require(URL(string: own))
            #expect(source.headers(for: url)?.count == 4, "\(own)")
        }
        for other in ["https://ads.test/", "http://site.test/book/1", "https://img.site.test/1.jpg"] {
            let url = try #require(URL(string: other))
            #expect(source.headers(for: url) == ["User-Agent": "UA"], "\(other)")
        }
    }

    @Test func aSourcesSecretsDoNotFollowARedirectElsewhere() async throws {
        OriginStubProtocol.script(["https://src.test/a": .redirect("https://src.test/b"),
                                   "https://src.test/b": .redirect("https://src-away.test/c"),
                                   "https://src-away.test/c": .body("text")])
        let page = try await BookSourceHTTPClient(session: OriginStubProtocol.session)
            .fetchPage(url: URL(string: "https://src.test/a")!, headers: ["User-Agent": "UA", "X-Site-Key": "k"])
        #expect(page == "text")
        let kept = OriginStubProtocol.requests(to: "https://src.test/b")
        let away = OriginStubProtocol.requests(to: "https://src-away.test/c")
        #expect(kept.first?.value(forHTTPHeaderField: "X-Site-Key") == "k")
        #expect(away.count == 1)
        #expect(away.first?.value(forHTTPHeaderField: "X-Site-Key") == nil)
        #expect(away.first?.value(forHTTPHeaderField: "User-Agent") == "UA")
    }
}
