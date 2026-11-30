import Foundation
import XCTest

/// Network-only fixture control. This never edits the app's database or stores.
/// The native owner starts/stops the task-owned loopback server by exact PID.
struct ReadrUIFixtureServer: Sendable {
    static let pdfSHA256 = "13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3"
    static let model = "readr-ui-provider-model"
    static let dummyKey = "readr-ui-fixture-key"
    static let catalogTitle = "Readr Lifecycle Catalog"
    static let bookTitle = "Readr Catalog Lifecycle PDF"
    let baseURL: URL

    init(environment: [String: String] = ProcessInfo.processInfo.environment) throws {
        guard environment["READR_UI_FIXTURE_ISOLATED"] == "1" else {
            throw FixtureError.configuration("The native runner must confirm an isolated app container/profile store")
        }
        guard let raw = environment["READR_UI_FIXTURE_URL"], let url = URL(string: raw),
              url.scheme == "http", url.host == "127.0.0.1", url.port != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.range(of: "^/[0-9a-f]{32}$", options: .regularExpression) != nil else {
            throw FixtureError.configuration("READR_UI_FIXTURE_URL must equal ready.json's scoped 127.0.0.1 baseURL")
        }
        baseURL = url
    }

    var providerBaseURL: URL { baseURL.appendingPathComponent("provider/v1") }
    var catalogURL: URL { baseURL.appendingPathComponent("catalog/feed.xml") }

    func state() async throws -> FixtureState {
        let data = try await request(path: "control/state")
        let result = try JSONDecoder().decode(FixtureState.self, from: data)
        guard result.protocolVersion == 1, result.runID == baseURL.lastPathComponent,
              result.pdfSHA256 == Self.pdfSHA256 else {
            throw FixtureError.configuration("The running fixture does not match the scoped run and pinned PDF")
        }
        return result
    }

    func waitForProviderAttempt(_ number: Int) async throws -> ProviderAttempt {
        let deadline = ContinuousClock.now + .seconds(20)
        while ContinuousClock.now < deadline {
            let snapshot = try await state()
            if let attempt = snapshot.providerAttempts.first(where: { $0.number == number }) {
                return attempt
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw FixtureError.timeout("The actual provider request \(number) did not reach the loopback fixture")
    }

    func releaseProviderAttempt(_ number: Int) async throws {
        _ = try await request(path: "control/provider/\(number)/release", method: "POST")
    }

    func waitForCompletedProviderAttempts(_ count: Int) async throws -> FixtureState {
        let deadline = ContinuousClock.now + .seconds(20)
        while ContinuousClock.now < deadline {
            let snapshot = try await state()
            if snapshot.providerAttempts.count > count {
                throw FixtureError.configuration("The fixture received an unexpected extra provider request")
            }
            if snapshot.providerAttempts.count == count,
               snapshot.providerAttempts.allSatisfy(\.completed) { return snapshot }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw FixtureError.timeout("The provider response receipts did not complete")
    }

    private func request(path: String, method: String = "GET") async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(path),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpMethod = method
        if method == "POST" { request.httpBody = Data() }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw FixtureError.configuration("The fixture control request failed: \(path)")
        }
        return data
    }

    struct FixtureState: Codable, Sendable {
        let protocolVersion: Int
        let runID: String
        let pdfSHA256: String
        let feedRequests: Int
        let pdfDownloads: Int
        let pdfBytesSent: Int
        let providerAttempts: [ProviderAttempt]
    }

    struct ProviderAttempt: Codable, Sendable {
        let number: Int
        let validFixtureRequest: Bool
        let waiting: Bool
        let released: Bool
        let completed: Bool
        let responseMarker: String?
    }

    enum FixtureError: Error, CustomStringConvertible {
        case configuration(String)
        case timeout(String)
        var description: String {
            switch self {
            case .configuration(let message), .timeout(let message): return message
            }
        }
    }
}

@MainActor
extension XCTestCase {
    func readrLaunchIsolatedFixtureApp(enableAI: Bool = false) -> XCUIApplication {
        // .keepExisting selects the real disk-backed store. A clean simulator
        // container is a runner precondition; no account or preference reset is
        // hidden in this helper. Later launches deliberately retain the data.
        launchApp(seed: .keepExisting, colorScheme: .light, enableAI: enableAI,
            extraLaunchArguments: ["--disable-kindle-convert", "-AppleLanguages", "(en)",
                                   "-AppleLocale", "en_US"])
    }

    @discardableResult
    func readrFixtureButton(_ id: String, in app: XCUIApplication, timeout: TimeInterval = 8) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        XCTAssertTrue(matches.element.waitForHittable(timeout: timeout), id)
        XCTAssertEqual(matches.count, 1, "One actual fixture action: \(id)")
        return matches.element
    }

    @discardableResult
    func readrFixtureElement(_ id: String, in app: XCUIApplication, timeout: TimeInterval = 8) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: id)
        XCTAssertTrue(matches.element.waitForExistence(timeout: timeout), id)
        XCTAssertEqual(matches.count, 1, "One actual fixture element: \(id)")
        return matches.element
    }

    func readrAttachFixtureState(_ fixture: ReadrUIFixtureServer, name: String) async throws {
        let state = try await fixture.state()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        let receipt = XCTAttachment(string: String(decoding: data, as: UTF8.self))
        receipt.name = name
        receipt.lifetime = .keepAlways
        add(receipt)
    }
}
