// Purpose: OAuth 2.0 PKCE authorization coordinator for MCP servers.
// Manages PKCE code generation, state verification, ASWebAuthenticationSession browser flow,
// token exchange, token refresh with rotation, and origin-bound Keychain storage.

#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(AuthenticationServices)
import AuthenticationServices
#endif
#if canImport(UIKit)
import UIKit
#endif

#if canImport(AuthenticationServices) && canImport(UIKit)
@MainActor
final class WebAuthPresentationAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = WebAuthPresentationAnchor()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }
}
#endif

struct PendingOAuthState: Sendable {
    let verifier: String
    let profileID: UUID
    let resourceEndpoint: URL
    let tokenEndpoint: URL
    let clientID: String
    let redirectURI: String
}

actor MCPOAuthCoordinator {
    private let secretStore: MCPSecretStore
    private var pendingStates: [String: PendingOAuthState] = [:]

    init(secretStore: MCPSecretStore = MCPSecretStore()) {
        self.secretStore = secretStore
    }

    /// Generates PKCE authorization parameters: state, code_verifier, code_challenge bound to resource origin.
    func generateAuthorizationParameters(
        forProfileID profileID: UUID,
        resourceEndpoint: URL,
        tokenEndpoint: URL,
        clientID: String = "",
        redirectURI: String = ""
    ) -> (state: String, codeChallenge: String, verifier: String) {
        let state = UUID().uuidString
        let verifier = Self.generateCodeVerifier()
        let challenge = Self.generateCodeChallenge(from: verifier)
        pendingStates[state] = PendingOAuthState(
            verifier: verifier,
            profileID: profileID,
            resourceEndpoint: resourceEndpoint,
            tokenEndpoint: tokenEndpoint,
            clientID: clientID,
            redirectURI: redirectURI
        )
        return (state: state, codeChallenge: challenge, verifier: verifier)
    }

    /// Convenience overload for tests defaulting endpoint identities.
    func generateAuthorizationParameters(
        forProfileID profileID: UUID,
        clientID: String = "",
        redirectURI: String = ""
    ) -> (state: String, codeChallenge: String, verifier: String) {
        let fallbackURL = URL(string: "https://mcp.local")!
        return generateAuthorizationParameters(
            forProfileID: profileID,
            resourceEndpoint: fallbackURL,
            tokenEndpoint: fallbackURL,
            clientID: clientID,
            redirectURI: redirectURI
        )
    }

    /// Prepares an OAuth authorization URL including client_id and redirect_uri.
    nonisolated func startOAuth(
        profileID: UUID,
        authorizationURL: URL,
        tokenURL: URL,
        clientID: String,
        redirectURI: String,
        scopes: [String] = []
    ) throws -> URL {
        var components = URLComponents(url: authorizationURL, resolvingAgainstBaseURL: true)
        var queryItems = components?.queryItems ?? []
        queryItems.append(URLQueryItem(name: "response_type", value: "code"))
        queryItems.append(URLQueryItem(name: "client_id", value: clientID))
        queryItems.append(URLQueryItem(name: "redirect_uri", value: redirectURI))
        queryItems.append(URLQueryItem(name: "state", value: UUID().uuidString))
        let verifier = Self.generateCodeVerifier()
        let challenge = Self.generateCodeChallenge(from: verifier)
        queryItems.append(URLQueryItem(name: "code_challenge", value: challenge))
        queryItems.append(URLQueryItem(name: "code_challenge_method", value: "S256"))
        if !scopes.isEmpty {
            queryItems.append(URLQueryItem(name: "scope", value: scopes.joined(separator: " ")))
        }
        components?.queryItems = queryItems
        guard let url = components?.url else {
            throw NSError(domain: "vreader.mcp.oauth", code: 400, userInfo: [NSLocalizedDescriptionKey: String(localized: "Invalid URL")])
        }
        return url
    }

    /// Launches an ASWebAuthenticationSession to authenticate the user and completes token exchange.
    @MainActor
    func startAuthorizationFlow(
        profileID: UUID,
        resourceEndpoint: URL,
        authorizationURL: URL,
        tokenEndpoint: URL,
        clientID: String,
        callbackScheme: String = "vreader-mcp-oauth"
    ) async throws {
        try Task.checkCancellation()
        let redirectURI = "\(callbackScheme)://callback"
        let params = await generateAuthorizationParameters(
            forProfileID: profileID,
            resourceEndpoint: resourceEndpoint,
            tokenEndpoint: tokenEndpoint,
            clientID: clientID,
            redirectURI: redirectURI
        )

        var components = URLComponents(url: authorizationURL, resolvingAgainstBaseURL: true)
        var queryItems = components?.queryItems ?? []
        queryItems.append(URLQueryItem(name: "response_type", value: "code"))
        queryItems.append(URLQueryItem(name: "client_id", value: clientID))
        queryItems.append(URLQueryItem(name: "redirect_uri", value: redirectURI))
        queryItems.append(URLQueryItem(name: "state", value: params.state))
        queryItems.append(URLQueryItem(name: "code_challenge", value: params.codeChallenge))
        queryItems.append(URLQueryItem(name: "code_challenge_method", value: "S256"))
        components?.queryItems = queryItems

        guard let authURL = components?.url else {
            throw NSError(domain: "vreader.mcp.oauth", code: 400, userInfo: [NSLocalizedDescriptionKey: String(localized: "Invalid authorization URL components")])
        }

#if canImport(AuthenticationServices) && canImport(UIKit)
        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: callbackScheme
            ) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: NSError(domain: "vreader.mcp.oauth", code: 500, userInfo: [NSLocalizedDescriptionKey: String(localized: "Unknown authentication session error")]))
                }
            }
            #if os(iOS)
            session.presentationContextProvider = WebAuthPresentationAnchor.shared
            #endif
            session.start()
        }

        guard let callbackComponents = URLComponents(url: callbackURL, resolvingAgainstBaseURL: true),
              let code = callbackComponents.queryItems?.first(where: { $0.name == "code" })?.value,
              let returnedState = callbackComponents.queryItems?.first(where: { $0.name == "state" })?.value else {
            throw NSError(domain: "vreader.mcp.oauth", code: 400, userInfo: [NSLocalizedDescriptionKey: String(localized: "Callback URL missing code or state parameter")])
        }

        guard returnedState == params.state else {
            throw NSError(domain: "vreader.mcp.oauth", code: 400, userInfo: [NSLocalizedDescriptionKey: String(localized: "Returned state does not match expected state")])
        }

        try await handleCallback(state: returnedState, code: code, tokenEndpoint: tokenEndpoint)
#else
        throw NSError(domain: "vreader.mcp.oauth", code: 501, userInfo: [NSLocalizedDescriptionKey: String(localized: "AuthenticationServices unavailable on this platform")])
#endif
    }

    /// Convenience overload when resourceEndpoint matches authorizationURL.
    @MainActor
    func startAuthorizationFlow(
        profileID: UUID,
        authorizationURL: URL,
        tokenEndpoint: URL,
        clientID: String,
        callbackScheme: String = "vreader-mcp-oauth"
    ) async throws {
        try await startAuthorizationFlow(
            profileID: profileID,
            resourceEndpoint: authorizationURL,
            authorizationURL: authorizationURL,
            tokenEndpoint: tokenEndpoint,
            clientID: clientID,
            callbackScheme: callbackScheme
        )
    }

    /// Handles authorization callback and completes token exchange, binding to resourceEndpoint.
    func handleCallback(
        state: String,
        code: String,
        tokenEndpoint: URL
    ) async throws {
        try Task.checkCancellation()
        guard let pending = pendingStates.removeValue(forKey: state) else {
            throw NSError(domain: "vreader.mcp.oauth", code: 400, userInfo: [NSLocalizedDescriptionKey: String(localized: "Invalid OAuth state")])
        }

        var request = URLRequest(url: tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var bodyParams: [String: String] = [
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": pending.verifier
        ]
        if !pending.clientID.isEmpty {
            bodyParams["client_id"] = pending.clientID
        }
        if !pending.redirectURI.isEmpty {
            bodyParams["redirect_uri"] = pending.redirectURI
        }

        request.httpBody = bodyParams
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw NSError(domain: "vreader.mcp.oauth", code: 401, userInfo: [NSLocalizedDescriptionKey: String(localized: "Token exchange failed")])
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessToken = json["access_token"] as? String else {
            throw NSError(domain: "vreader.mcp.oauth", code: 422, userInfo: [NSLocalizedDescriptionKey: String(localized: "Malformed token response")])
        }

        let refreshToken = json["refresh_token"] as? String
        // Save access & refresh tokens bound to the MCP resource endpoint origin
        try secretStore.saveOAuthTokens(
            accessToken: accessToken,
            refreshToken: refreshToken,
            forProfileID: pending.profileID,
            endpoint: pending.resourceEndpoint
        )
    }

    /// Handles authorization callback with simulated or pre-fetched token response data, binding to resourceEndpoint.
    func handleCallback(
        state: String,
        code: String,
        responseData: Data
    ) async throws {
        try Task.checkCancellation()
        guard let pending = pendingStates.removeValue(forKey: state) else {
            throw NSError(domain: "vreader.mcp.oauth", code: 400, userInfo: [NSLocalizedDescriptionKey: String(localized: "Invalid OAuth state")])
        }

        guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any],
              let accessToken = json["access_token"] as? String else {
            throw NSError(domain: "vreader.mcp.oauth", code: 422, userInfo: [NSLocalizedDescriptionKey: String(localized: "Malformed token response")])
        }

        let refreshToken = json["refresh_token"] as? String
        // Save access & refresh tokens bound to the MCP resource endpoint origin
        try secretStore.saveOAuthTokens(
            accessToken: accessToken,
            refreshToken: refreshToken,
            forProfileID: pending.profileID,
            endpoint: pending.resourceEndpoint
        )
    }

    /// Refreshes the OAuth access token using the stored refresh token keyed to resourceEndpoint with rotation support.
    func refreshToken(
        forProfileID profileID: UUID,
        resourceEndpoint: URL,
        tokenEndpoint: URL,
        clientID: String? = nil,
        responseData: Data? = nil
    ) async throws -> String {
        try Task.checkCancellation()
        guard let refreshToken = secretStore.fetchRefreshToken(forProfileID: profileID, endpoint: resourceEndpoint) else {
            throw NSError(domain: "vreader.mcp.oauth", code: 404, userInfo: [NSLocalizedDescriptionKey: String(localized: "No refresh token available")])
        }

        let data: Data
        if let responseData {
            data = responseData
        } else {
            var request = URLRequest(url: tokenEndpoint)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

            var bodyParams: [String: String] = [
                "grant_type": "refresh_token",
                "refresh_token": refreshToken
            ]
            if let clientID, !clientID.isEmpty {
                bodyParams["client_id"] = clientID
            }

            request.httpBody = bodyParams
                .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" }
                .joined(separator: "&")
                .data(using: .utf8)

            let (receivedData, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
                throw NSError(domain: "vreader.mcp.oauth", code: 401, userInfo: [NSLocalizedDescriptionKey: String(localized: "Token refresh failed")])
            }
            data = receivedData
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let newAccessToken = json["access_token"] as? String else {
            throw NSError(domain: "vreader.mcp.oauth", code: 422, userInfo: [NSLocalizedDescriptionKey: String(localized: "Malformed token refresh response")])
        }

        // Handle refresh-token rotation
        let newRefreshToken = json["refresh_token"] as? String ?? refreshToken
        try secretStore.saveOAuthTokens(
            accessToken: newAccessToken,
            refreshToken: newRefreshToken,
            forProfileID: profileID,
            endpoint: resourceEndpoint
        )
        return newAccessToken
    }

    /// Backwards-compatible overload using tokenEndpoint as resource origin.
    func refreshToken(forProfileID profileID: UUID, tokenEndpoint: URL, clientID: String? = nil) async throws -> String {
        try await refreshToken(forProfileID: profileID, resourceEndpoint: tokenEndpoint, tokenEndpoint: tokenEndpoint, clientID: clientID)
    }

    /// Disconnects and removes all credentials for a profile.
    func logout(profileID: UUID, endpoint: URL? = nil) throws {
        cancelPending(forProfileID: profileID)
        try secretStore.deleteCredentials(forProfileID: profileID, endpoint: endpoint)
    }

    func logout(profileID: UUID, resourceEndpoint: URL) throws {
        try logout(profileID: profileID, endpoint: resourceEndpoint)
    }

    func cancelPending(forProfileID profileID: UUID) {
        pendingStates = pendingStates.filter { $0.value.profileID != profileID }
    }

    private static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func generateCodeChallenge(from verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
