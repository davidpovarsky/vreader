import XCTest
import UIKit

/// Real PhotosPicker selection on the existing owned one-PDF library.
/// No reset/import/reader-open/store write. Host witnesses and visual review remain required.
@MainActor
final class ReadrManualCoverAcceptanceTests: XCTestCase {
    var app: XCUIApplication!
    var witnesses: [[String: Any]] = []
    let fingerprint =
        "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
    let assetLabel = "Photo, 07 December, 19:26"
    let assetSHA = "e5eaf0751d7b496902fe782a93b32a70b1a784709d0785102c5328dc9186f6da"

    struct CardWitness {
        let frame: CGRect
        let bodySHA: String
    }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        try MainActor.assumeIsolated {
            defer { testCase.app = nil }
            try testCase.attachManualEvidence()
            if (testCase.testRun?.failureCount ?? 0) == 0, let app = testCase.app {
                testCase.readrCapture(app, "manual-cover-acceptance-end")
                app.terminate()
            }
        }
    }

    func testSelectObservedPhotosAssetAndPreserveManualCoverAcrossRelaunch() async throws {
        let environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(environment["READR_LOCAL_COVER_FIXTURE_ISOLATED"], "1")
        XCTAssertEqual(environment["READR_MANUAL_COVER_INPUT_SHA256"], assetSHA,
                       "Host must verify the existing IMG_0007.PNG asset and retain a fresh DB/cache baseline")
        app = launchApp(
            seed: .keepExisting, colorScheme: .light, resetPreferences: false,
            extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.launchArguments.contains("--uitesting-no-seed"))
        XCTAssertFalse(app.launchArguments.contains("--reset-preferences"))

        readrShowAllBooks(in: app)
        XCTAssertTrue(libraryBooks.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(libraryBooks.count, 1)
        let originalWasGrid = libraryBooks.element.identifier == "bookCard_" + fingerprint
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint]
            .contains(libraryBooks.element.identifier))
        let book = libraryCard(grid: true)
        try await requireStableFrame(book, expected: book.frame)
        let before = try captureManualCard(book, stage: "before-selection-all-books-grid")

        book.press(forDuration: 1.2)
        let setCover = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "photo", "Set Cover"))
        XCTAssertTrue(setCover.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(setCover.count, 1)
        XCTAssertEqual(setCover.element.label, "Set Cover")
        XCTAssertTrue(setCover.element.isEnabled)
        readrCapture(app, "manual-cover-before-picker")
        XCTAssertFalse(app.buttons.matching(NSPredicate(
            format: "label == %@", "Remove Cover")).firstMatch.exists,
                       "Refuse to overwrite an existing manual cover or a previous partial attempt")
        setCover.element.tap()

        let pickers = app.scrollViews.matching(identifier: "photosView_content_scroll_view")
        XCTAssertTrue(pickers.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(pickers.count, 1, "Require the actually observed native Photos content")
        let assets = pickers.element.images.matching(identifier: "PXGGridLayout-Info")
        let selected = assets.matching(NSPredicate(format: "label == %@", assetLabel))
        let assetsReady = await readrWaitUntil(timeout: 15) {
            assets.count == 7 && selected.count == 1
        }
        readrCapture(app, "manual-cover-picker-before-unique-asset-selection")
        XCTAssertTrue(assetsReady, "The observed native assets must finish loading")
        XCTAssertEqual(assets.count, 7, "This case uses the closed observed seven-asset fixture")
        XCTAssertEqual(selected.count, 1, "Never choose an arbitrary first photo")
        let asset = selected.element
        XCTAssertEqual(asset.identifier, "PXGGridLayout-Info")
        XCTAssertEqual(asset.label, assetLabel)
        XCTAssertTrue(asset.waitForHittable(timeout: 8))
        let assetShot = XCTAttachment(screenshot: asset.screenshot())
        assetShot.name = "manual-cover-exact-observed-asset-crop"
        assetShot.lifetime = .keepAlways
        add(assetShot)
        witnesses.append([
            "stage": "selected-system-asset", "identifier": asset.identifier,
            "label": asset.label, "frame_points": rect(asset.frame),
            "source_filename": "IMG_0007.PNG", "source_sha256": assetSHA,
            "selection_policy": "unique observed Image identifier and exact label, never index"
        ])
        asset.tap()
        XCTAssertTrue(pickers.firstMatch.waitForDisappearance(timeout: 20),
                      "Single-selection PhotosPicker must finish through the real product route")

        let changed = libraryCard(grid: true)
        let deadline = ContinuousClock.now.advanced(by: .seconds(20))
        var lastChangedSHA: String?
        var consecutiveStableSamples = 0
        repeat {
            let sample = try cardBodySHA(changed.screenshot())
            if sample != before.bodySHA {
                consecutiveStableSamples = sample == lastChangedSHA
                    ? consecutiveStableSamples + 1 : 1
                lastChangedSHA = sample
                if consecutiveStableSamples >= 4 { break }
            } else {
                lastChangedSHA = nil
                consecutiveStableSamples = 0
            }
            try await Task.sleep(for: .milliseconds(250))
        } while ContinuousClock.now < deadline
        let after = try captureManualCard(changed, stage: "after-selection-all-books-grid")
        XCTAssertGreaterThanOrEqual(consecutiveStableSamples, 4,
                                    "Changed card pixels must settle after real Photos selection")
        XCTAssertEqual(after.bodySHA, try XCTUnwrap(lastChangedSHA))
        XCTAssertNotEqual(after.bodySHA, before.bodySHA)
        assertSameFrame(after.frame, before.frame)
        try await requireStableFrame(changed, expected: before.frame)

        let manual = try await captureManualSurfaces(epoch: "manual")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.launchArguments.contains("--reset-preferences"))
        let reopened = try await captureManualSurfaces(epoch: "relaunch")
        XCTAssertEqual(Set(manual.keys), Set(reopened.keys))
        for key in manual.keys.sorted() {
            let first = try XCTUnwrap(manual[key])
            let later = try XCTUnwrap(reopened[key])
            assertSameFrame(later.frame, first.frame)
            XCTAssertEqual(later.bodySHA, first.bodySHA,
                           "Manual artwork body must survive relaunch on " + key)
        }

        // Restore the original grid/list choice through UI, then check the real
        // product's conditional manual-file action. Do not tap Remove Cover.
        readrShowAllBooks(in: app)
        let finalBook = libraryCard(grid: originalWasGrid)
        finalBook.press(forDuration: 1.2)
        let removeCover = app.buttons.matching(NSPredicate(
            format: "label == %@", "Remove Cover"))
        let persisted = removeCover.firstMatch.waitForExistence(timeout: 10)
        readrCapture(app, "manual-cover-relaunch-conditional-remove-action")
        XCTAssertTrue(persisted, "Existing product menu must observe the saved manual cover file")
        XCTAssertEqual(removeCover.count, 1)
        XCTAssertEqual(removeCover.element.label, "Remove Cover")
        witnesses.append([
            "stage": "after-relaunch-manual-file-action", "canonical_fingerprint": fingerprint,
            "remove_cover_action_present": true, "remove_cover_action_invoked": false,
            "original_library_mode_restored": originalWasGrid ? "grid" : "list"
        ])
    }
}
