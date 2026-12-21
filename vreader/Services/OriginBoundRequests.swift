// Purpose: Keeps what a server was trusted with (a password, a cookie, a token) at that server.
//
// Key decisions:
// - An origin is scheme, host and port together, so nothing given to an https server is ever
//   sent over plain http, nor to another port or subdomain.
// - The decision is made for every request, including each redirect: URLSession drops only the
//   Authorization header when it follows one, and carries every other header to the new host.
// - A request to another origin still goes out, without the secrets. The server decides.
//
// @coordinates-with: OPDSClient.swift, BookSourceHTTPClient.swift, PipelineTypes.swift

import Foundation

/// The scheme, host and port of a web address.
struct WebOrigin: Hashable, Sendable {
    let scheme: String
    let host: String
    let port: Int

    /// Nil unless the address is an http or https one with a host.
    init?(_ url: URL?) {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else { return nil }
        self.init(scheme: scheme, host: host, port: url.port)
    }

    init(scheme: String, host: String, port: Int?) {
        self.scheme = scheme
        // "example.org." names the same host as "example.org".
        self.host = host.hasSuffix(".") ? String(host.dropLast()) : host
        self.port = port ?? (scheme == "https" ? 443 : 80)
    }
}

/// Follows a request's redirects and answers its authentication challenges with the credentials
/// only where they belong.
final class OriginBoundAuthorizer: NSObject, URLSessionTaskDelegate, Sendable {
    private let credentials: OPDSCredentials?

    init(credentials: OPDSCredentials?) {
        self.credentials = credentials
    }

    /// The request as it may be sent: with the credentials at their origin, without any elsewhere.
    func authorized(_ request: URLRequest) -> URLRequest {
        var request = request
        request.setValue(credentials?.authorization(for: request.url), forHTTPHeaderField: "Authorization")
        return request
    }

    /// The credential for a server's challenge; nil goes on without one, to the server's refusal.
    func credential(for space: URLProtectionSpace, previousFailures: Int) -> URLCredential? {
        guard let credentials, !space.isProxy(), previousFailures == 0, let scheme = space.protocol?.lowercased(),
              WebOrigin(scheme: scheme, host: space.host.lowercased(), port: space.port) == credentials.origin
        else { return nil }
        return URLCredential(user: credentials.username, password: credentials.password, persistence: .none)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(WebOrigin(request.url) == nil ? nil : authorized(request))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let method = challenge.protectionSpace.authenticationMethod
        guard method == NSURLAuthenticationMethodHTTPBasic || method == NSURLAuthenticationMethodHTTPDigest
                || method == NSURLAuthenticationMethodDefault else {
            // The server's certificate, and anything else that is not this password's.
            completionHandler(.performDefaultHandling, nil)
            return
        }
        completionHandler(.useCredential, credential(for: challenge.protectionSpace,
                                                     previousFailures: challenge.previousFailureCount))
    }
}

/// The headers a book source sets. A site's cookies, keys and tokens stay with it; what only
/// describes the request goes along anywhere.
enum SourceHeaders {
    /// Everything not named here is taken for a secret: a site can name its token anything.
    private static let plain: Set<String> = [
        "accept", "accept-charset", "accept-encoding", "accept-language", "cache-control", "connection",
        "content-type", "dnt", "pragma", "referer", "upgrade-insecure-requests", "user-agent", "x-requested-with"
    ]

    static func isPlain(_ name: String) -> Bool { plain.contains(name.lowercased()) }

    static func withoutSecrets(_ headers: [String: String]) -> [String: String] {
        headers.filter { isPlain($0.key) }
    }
}

/// Takes a source's secret headers off a request that is redirected to another origin.
final class SourceRedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    private let origin: WebOrigin?
    private let secrets: [String]

    init(url: URL, headers: [String: String]) {
        origin = WebOrigin(url)
        secrets = headers.keys.filter { !SourceHeaders.isPlain($0) }
    }

    func followed(_ request: URLRequest) -> URLRequest? {
        guard let target = WebOrigin(request.url) else { return nil }
        guard target != origin else { return request }
        var request = request
        for name in secrets { request.setValue(nil, forHTTPHeaderField: name) }
        return request
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(followed(request))
    }
}
