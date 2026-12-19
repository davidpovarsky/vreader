import Foundation
import XCTest

/// Uses the live Nook workspace, original parser and on-disk article store.
@MainActor
final class ReadrNookArticleLifecycleTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testRefreshDownloadReopenAndRemoveArticle() async throws {
        let fixture = try NookLifecycleFixture(scenario: "reading")
        try await fixture.requireFreshRun()
        var app = openWorkspace()
        followFixture(fixture, in: app)
        openArticle(fixture.articleID, title: fixture.articleTitle, in: app)
        assertBody("Nook lifecycle revision one", in: app)

        try await fixture.setStage("revised")
        tapMore("nookArticleRefresh", titled: "Refresh", in: app)
        assertBody("Nook lifecycle revision two", in: app)
        XCTAssertTrue(body("Nook lifecycle revision one", in: app).waitForDisappearance(timeout: 8))
        let refreshed = try await fixture.receipt()
        XCTAssertGreaterThanOrEqual(refreshed.revisedArticleResponses, 1)
        readrCapture(app, "nook-article-refreshed-from-origin")

        tapMore("nookArticleSaveOffline", titled: "Save Offline", in: app)
        selectSource("Downloaded", in: app)
        _ = exactRow(fixture.articleID, in: app, timeout: 25)
        let blocked = try await fixture.setStage("blocked")
        app.terminate()
        app = openWorkspace()
        selectSource("Downloaded", in: app)
        openArticle(fixture.articleID, title: fixture.articleTitle, in: app)
        assertBody("Nook lifecycle revision two", in: app)
        let reopened = try await fixture.receipt()
        XCTAssertEqual(reopened.stage, "blocked")
        XCTAssertEqual(reopened.revisedArticleResponses, blocked.revisedArticleResponses)
        XCTAssertEqual(reopened.baselineArticleResponses, blocked.baselineArticleResponses)
        readrCapture(app, "nook-downloaded-reopened-with-origin-blocked")

        exactRow(fixture.articleID, in: app).press(forDuration: 1)
        menuItem("Remove Download", in: app).tap()
        selectSource("Downloaded", in: app)
        XCTAssertTrue(app.staticTexts["No downloaded stories"].waitForExistence(timeout: 12))
        XCTAssertFalse(articleRow(fixture.articleID, in: app).exists)

        selectSource(fixture.feedTitle, in: app)
        openArticle(fixture.articleID, title: fixture.articleTitle, in: app)
        tapMore("nookArticleDelete", titled: "Delete Article", in: app)
        XCTAssertTrue(app.staticTexts["Delete this article?"].waitForExistence(timeout: 10))
        menuItem("Delete Article", in: app).tap()
        XCTAssertTrue(articleRow(fixture.articleID, in: app).waitForDisappearance(timeout: 12))
        _ = exactRow(fixture.companionID, in: app)

        app.terminate()
        app = openWorkspace()
        selectSource(fixture.feedTitle, in: app)
        _ = exactRow(fixture.companionID, in: app)
        XCTAssertFalse(articleRow(fixture.articleID, in: app).exists)
        try await attachReceipt(fixture, named: "nook-offline-and-deletion-receipt")
        readrCapture(app, "nook-deletion-persists-with-companion-preserved")
    }

    func testOpenOriginalLoadsTheExactSourceInSafari() async throws {
        let fixture = try NookLifecycleFixture(scenario: "source")
        try await fixture.requireFreshRun()
        let app = openWorkspace()
        followFixture(fixture, in: app)
        openArticle(fixture.articleID, title: fixture.articleTitle, in: app)
        assertBody("Nook lifecycle revision one", in: app)

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        let before = try await fixture.receipt()
        XCTAssertEqual(before.sourceProofResponses, 0)
        tapMore("nookArticleOpenOriginal", titled: "Open Original", in: app)
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20))
        let proof = safari.webViews.links["Open Nook lifecycle source proof"]
        XCTAssertTrue(proof.waitForHittable(timeout: 20))
        proof.tap()
        XCTAssertTrue(safari.webViews.staticTexts["Nook lifecycle source verified"].waitForExistence(timeout: 15))
        let opened = try await fixture.receipt()
        XCTAssertEqual(opened.sourceProofResponses, 1)
        XCTAssertGreaterThan(opened.baselineArticleResponses, before.baselineArticleResponses)
        readrCapture(safari, "nook-original-source-proof-in-safari")

        app.activate()
        let heading = app.staticTexts["nookArticleTitle"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        XCTAssertEqual(heading.label, fixture.articleTitle)
        try await attachReceipt(fixture, named: "nook-original-opening-receipt")
    }

    private func openWorkspace() -> XCUIApplication {
        let app = launchApp(seed: .keepExisting, colorScheme: .light,
                            extraLaunchArguments: ["--disable-kindle-convert", "-AppleLanguages", "(en)",
                                                   "-AppleLocale", "en_US", "-asufa.article.interface", "nook"])
        readrSelectSidebarDestination("readrSidebarArticles", in: app)
        _ = readrFixtureButton("nookWorkspaceActions", in: app, timeout: 25)
        XCTAssertTrue(app.buttons["nookToggleArticleList"].waitForExistence(timeout: 8),
                      "Use a regular-width iPad workspace")
        return app
    }

    private func followFixture(_ fixture: NookLifecycleFixture, in app: XCUIApplication) {
        readrFixtureButton("nookWorkspaceActions", in: app).tap()
        menuItem("Follow a Site", id: "nookFollowSiteAction", in: app).tap()
        let address = app.textFields["nookFollowSiteURL"]
        XCTAssertTrue(address.waitForHittable(timeout: 10))
        address.tap()
        address.typeText(fixture.feedURL.absoluteString)
        readrFixtureButton("nookFollowSiteSubmit", in: app).tap()
        XCTAssertTrue(address.waitForDisappearance(timeout: 25))
        _ = exactRow(fixture.articleID, in: app)
    }

    private func selectSource(_ title: String, in app: XCUIApplication) {
        readrFixtureButton("nookWorkspaceSourceMenu", in: app, timeout: 15).tap()
        // A long-lived library can have more feeds than fit in the system
        // menu. Its collection reports full content height, even for rows
        // clipped by the popover. Drag between visible rows in that menu.
        let predicate = NSPredicate(format: "label == %@", title)
        let target = app.buttons.matching(predicate).firstMatch
        if target.waitForExistence(timeout: 5), !target.isHittable {
            let menus = app.collectionViews.containing(predicate)
            for _ in 0..<12 {
                if target.isHittable || menus.count != 1 { break }
                let visible = menus.element.buttons.allElementsBoundByIndex
                    .filter { $0.isHittable }.sorted { $0.frame.midY < $1.frame.midY }
                guard visible.count >= 4 else { break }
                let low = visible[1]
                let high = visible[visible.count - 2]
                let below = target.frame.midY > high.frame.midY
                let center = CGVector(dx: 0.5, dy: 0.5)
                let start = (below ? high : low).coordinate(withNormalizedOffset: center)
                let end = (below ? low : high).coordinate(withNormalizedOffset: center)
                start.press(forDuration: 0.1, thenDragTo: end)
            }
        }
        menuItem(title, in: app).tap()
    }

    private func articleRow(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "nookArticleRow_" + id).firstMatch
    }

    private func exactRow(_ id: String, in app: XCUIApplication, timeout: TimeInterval = 15) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: "nookArticleRow_" + id)
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: timeout), "Expected a real selectable Nook row")
        XCTAssertEqual(matches.count, 1)
        return matches.element
    }

    private func openArticle(_ id: String, title: String, in app: XCUIApplication) {
        let row = exactRow(id, in: app)
        let heading = app.staticTexts["nookArticleTitle"]
        if !heading.exists || heading.label != title { row.tap() }
        XCTAssertTrue(heading.waitForExistence(timeout: 15))
        XCTAssertEqual(heading.label, title)
        let skip = app.buttons["Skip"].firstMatch
        if skip.exists && skip.isHittable {
            skip.tap()
            XCTAssertTrue(skip.waitForDisappearance(timeout: 8))
        }
    }

    private func tapMore(_ id: String, titled title: String, in app: XCUIApplication) {
        readrFixtureButton("nookArticleMore", in: app, timeout: 15).tap()
        menuItem(title, id: id, in: app).tap()
    }

    private func menuItem(_ title: String, id: String? = nil, in app: XCUIApplication) -> XCUIElement {
        let predicate = id.map { NSPredicate(format: "identifier == %@ OR label == %@", $0, title) }
            ?? NSPredicate(format: "label == %@", title)
        let matches = app.buttons.matching(predicate)
        if matches.firstMatch.waitForHittable(timeout: 5) {
            XCTAssertEqual(matches.count, 1, "Expected one menu action for \(title)")
            return matches.element
        }
        let links = app.links.matching(predicate)
        XCTAssertTrue(links.firstMatch.waitForHittable(timeout: 5), "Expected the menu action \(title)")
        XCTAssertEqual(links.count, 1)
        return links.element
    }

    private func body(_ marker: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", marker)).firstMatch
    }

    private func assertBody(_ marker: String, in app: XCUIApplication) {
        XCTAssertTrue(body(marker, in: app).waitForExistence(timeout: 30),
                      "The fixture marker must be visible in the actual Nook reader")
    }

    private func attachReceipt(_ fixture: NookLifecycleFixture, named name: String) async throws {
        let receipt = try await fixture.receipt()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(receipt)
        let attachment = XCTAttachment(string: String(decoding: data, as: UTF8.self))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private struct NookLifecycleFixture {
    struct Receipt: Codable {
        let runID: String
        let scenario: String
        let stage: String
        let feedRequests: Int
        let baselineArticleResponses: Int
        let revisedArticleResponses: Int
        let blockedArticleResponses: Int
        let sourceProofResponses: Int
    }

    let baseURL: URL
    let runID: String
    let scenario: String

    init(scenario: String) throws {
        let env = ProcessInfo.processInfo.environment
        guard env["READR_NOOK_LIFECYCLE_ISOLATED"] == "1",
              let raw = env["READR_NOOK_LIFECYCLE_URL"],
              let url = URL(string: raw), url.scheme == "http", url.host == "127.0.0.1", url.port != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.range(of: "^/[0-9a-f]{32}$", options: .regularExpression) != nil else {
            throw ReadrUIFixtureServer.FixtureError.configuration(
                "Set READR_NOOK_LIFECYCLE_URL to this run's loopback fixture and attest an isolated container")
        }
        runID = url.lastPathComponent
        self.scenario = scenario
        baseURL = url.appendingPathComponent(scenario)
    }

    var feedURL: URL { baseURL.appendingPathComponent("feed.xml") }
    // A reused simulator can keep the feeds from earlier fixture runs.
    var feedTitle: String { "Nook Lifecycle \(scenario.capitalized) Feed \(runID)" }
    var articleTitle: String { "Nook Lifecycle \(scenario.capitalized) Article" }
    var articleID: String { feedURL.absoluteString + "#nook-lifecycle-article" }
    var companionID: String { feedURL.absoluteString + "#nook-lifecycle-companion" }

    func requireFreshRun() async throws {
        let fresh = try await receipt()
        XCTAssertEqual(fresh.stage, "baseline")
        XCTAssertEqual(fresh.feedRequests, 0)
        XCTAssertEqual(fresh.baselineArticleResponses, 0)
        XCTAssertEqual(fresh.sourceProofResponses, 0)
    }

    func receipt() async throws -> Receipt {
        try await control("receipt", method: "GET")
    }

    @discardableResult
    func setStage(_ stage: String) async throws -> Receipt {
        let result = try await control(stage, method: "POST")
        XCTAssertEqual(result.stage, stage)
        return result
    }

    private func control(_ route: String, method: String) async throws -> Receipt {
        let url = baseURL.appendingPathComponent("control").appendingPathComponent(route)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpMethod = method
        if method == "POST" { request.httpBody = Data() }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ReadrUIFixtureServer.FixtureError.configuration("Nook lifecycle fixture control failed at \(route)")
        }
        let receipt = try JSONDecoder().decode(Receipt.self, from: data)
        guard receipt.runID == runID, receipt.scenario == scenario else {
            throw ReadrUIFixtureServer.FixtureError.configuration("Nook fixture receipt belongs to a different run")
        }
        return receipt
    }
}
