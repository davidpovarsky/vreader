import XCTest
import UIKit
import CryptoKit

/// Continues the already completed real Photos selection; never selects/replaces/removes a cover.
/// UI144's original failed test and its broad-card assertions remain unchanged.
@MainActor
final class ReadrManualCoverContinuationTests: XCTestCase {
    private var app: XCUIApplication!
    private var witnesses: [[String: Any]] = []
    private let fingerprint =
        "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
    private let existingJPEG =
        "a7823307df56a4ee46efa6584844f9fcf11beb129cb44dbe9565484b78dfe6b0"
    // Exact full native Image region in all four closed UI144 list screenshots.
    // This continuation is deliberately scoped to the same owned iPad fixture/layout.
    private let verifiedListArtwork =
        "90x133:3aa14542871ac6b09761650b225e2deb249d6b001b53f3f42218a5124c849c32"

    private struct ArtworkWitness {
        let cardFrame: CGRect
        let imageFrame: CGRect
        let pixels: CGRect
        let sha: String
    }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        try MainActor.assumeIsolated {
            defer { testCase.app = nil }
            let data = try JSONSerialization.data(withJSONObject: [
                "scope": "EXISTING_MANUAL_COVER_NATIVE_IMAGE_CONTINUATION",
                "canonical_fingerprint": testCase.fingerprint,
                "host_existing_jpeg_sha256": testCase.existingJPEG,
                "no_seed_reset_import_reader_open_photo_selection_or_cover_write": true,
                "original_UI144_failure": "PRESERVED_SEPARATELY_0_OF_1",
                "host_db_pdf_notes_sessions_cache_and_cover_witness": "REQUIRED_SEPARATELY",
                "visual_review": "REQUIRES_ACTUAL_SCREENSHOT_REVIEW",
                "witnesses": testCase.witnesses
            ], options: [.prettyPrinted, .sortedKeys])
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = "manual-cover-native-image-continuation.json"
            attachment.lifetime = .keepAlways
            testCase.add(attachment)
            if let app = testCase.app {
                testCase.readrCapture(app, "manual-cover-continuation-end")
                if (testCase.testRun?.failureCount ?? 0) == 0 { app.terminate() }
            }
        }
    }

    func testExistingManualArtworkPersistsOnSixSurfacesAcrossRelaunch() async throws {
        let environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(environment["READR_LOCAL_COVER_FIXTURE_ISOLATED"], "1")
        XCTAssertEqual(environment["READR_MANUAL_COVER_EXISTING_JPEG_SHA256"], existingJPEG,
                       "Host must freshly verify the already selected manual JPEG and baseline existing data")
        app = launchApp(seed: .keepExisting, colorScheme: .light, resetPreferences: false,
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
        requireExistingCoverAction(grid: originalWasGrid, stage: "existing-before-surfaces")

        let initial = try await captureSurfaces(epoch: "existing")
        XCTAssertEqual(Set(initial.keys), Set([
            "all-books-grid", "all-books-list", "pdfs-grid", "pdfs-list",
            "home-continue", "home-recent"
        ]))
        for key in ["all-books-list", "pdfs-list"] {
            XCTAssertEqual(try XCTUnwrap(initial[key]).sha, verifiedListArtwork,
                           "Require the actual previously selected Hebrew artwork, not a stable placeholder")
        }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.launchArguments.contains("--reset-preferences"))
        let reopened = try await captureSurfaces(epoch: "relaunch")
        XCTAssertEqual(Set(initial.keys), Set(reopened.keys))
        for key in initial.keys.sorted() {
            let first = try XCTUnwrap(initial[key])
            let later = try XCTUnwrap(reopened[key])
            assertFrame(later.cardFrame, first.cardFrame)
            assertFrame(later.imageFrame, first.imageFrame)
            XCTAssertEqual(later.pixels, first.pixels)
            XCTAssertEqual(later.sha, first.sha, "Whole native Image must survive relaunch: " + key)
        }
        readrShowAllBooks(in: app)
        requireExistingCoverAction(grid: originalWasGrid, stage: "relaunch-original-mode-restored")
        XCTAssertEqual(libraryBooks.element.identifier,
                       (originalWasGrid ? "bookCard_" : "bookRow_") + fingerprint)
        witnesses.append(["stage": "completed", "six_surface_pairs": 6,
                          "original_mode_restored": originalWasGrid ? "grid" : "list",
                          "remove_cover_action_invoked": false])
    }

    private var libraryBooks: XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    private func component(_ identifier: String) -> XCUIElement {
        let elements = app.descendants(matching: .any).matching(identifier: identifier)
        XCTAssertTrue(elements.firstMatch.waitForExistence(timeout: 15), identifier)
        XCTAssertEqual(elements.count, 1)
        return elements.element
    }

    private func libraryCard(grid: Bool) -> XCUIElement {
        XCTAssertTrue(libraryBooks.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(libraryBooks.count, 1)
        let identifier = (grid ? "bookCard_" : "bookRow_") + fingerprint
        if !app.buttons[identifier].exists { readrTapLibraryAction("viewModeToggle", in: app) }
        let cards = app.buttons.matching(identifier: identifier)
        XCTAssertTrue(cards.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(libraryBooks.count, 1)
        return cards.element
    }

    private func requireExistingCoverAction(grid: Bool, stage: String) {
        libraryCard(grid: grid).press(forDuration: 1.2)
        let action = app.buttons.matching(NSPredicate(format: "label == %@", "Remove Cover"))
        XCTAssertTrue(action.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(action.count, 1)
        XCTAssertTrue(action.element.isEnabled)
        readrCapture(app, stage + "-conditional-remove-action")
        witnesses.append(["stage": stage, "remove_cover_action_present": true,
                          "remove_cover_action_invoked": false])
        // Existing noninteractive header, outside the menu and every book card.
        // Dismiss through UI without opening a reader or invoking a cover action.
        component("readrLibraryTitle").tap()
        XCTAssertTrue(action.firstMatch.waitForDisappearance(timeout: 5))
    }

    private func captureSurfaces(epoch: String) async throws -> [String: ArtworkWitness] {
        var result: [String: ArtworkWitness] = [:]
        for (destination, title, key) in [
            ("readrSidebarLibrary", "All Books", "all-books"),
            ("readrSidebarPDFs", "PDFs", "pdfs")
        ] {
            readrSelectSidebarDestination(destination, in: app)
            XCTAssertEqual(component("readrLibraryTitle").label, title)
            for grid in [true, false] {
                let key = key + (grid ? "-grid" : "-list")
                result[key] = try await captureArtwork(libraryCard(grid: grid), stage: epoch + "-" + key)
            }
        }
        readrSelectSidebarDestination("readrSidebarHome", in: app)
        for (prefix, shelf, key) in [
            ("continueCard_", "continueReadingRail", "home-continue"),
            ("recentCard_", "recentlyAddedRail", "home-recent")
        ] {
            let home = component("readrHomeView")
            let cards = component(shelf).descendants(matching: .any)
                .matching(identifier: prefix + fingerprint)
            XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 15))
            XCTAssertEqual(cards.count, 1)
            let card = cards.element
            for _ in 0..<6 {
                if card.isHittable && home.frame.contains(card.frame) { break }
                if prefix == "continueCard_" { home.swipeDown() } else { home.swipeUp() }
            }
            XCTAssertTrue(card.waitForHittable(timeout: 5))
            XCTAssertTrue(home.frame.contains(card.frame))
            result[key] = try await captureArtwork(card, stage: epoch + "-" + key)
        }
        return result
    }

    private func captureArtwork(_ card: XCUIElement, stage: String) async throws -> ArtworkWitness {
        XCTAssertTrue(card.waitForHittable(timeout: 10))
        XCTAssertTrue(card.identifier.hasSuffix(fingerprint))
        let images = card.descendants(matching: .image)
        XCTAssertTrue(images.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(images.count, 1, "The closed native AX tree exposes one real cover Image per card")
        let image = images.element
        let cardFrame = card.frame
        let imageFrame = image.frame
        for _ in 0..<4 {
            try await Task.sleep(for: .milliseconds(250))
            assertFrame(card.frame, cardFrame)
            assertFrame(image.frame, imageFrame)
        }
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(window, CGRect(x: 0, y: 0, width: 820, height: 1180),
                       "This exact artwork reference belongs to the observed owned portrait iPad fixture")
        XCTAssertTrue(window.contains(cardFrame))
        XCTAssertTrue(cardFrame.contains(imageFrame))
        XCTAssertGreaterThan(imageFrame.width, 40)
        XCTAssertGreaterThan(imageFrame.height, 60)
        let shot = XCUIScreen.main.screenshot()
        XCTAssertEqual(shot.image.imageOrientation, .up)
        let bitmap = try XCTUnwrap(shot.image.cgImage)
        XCTAssertEqual(bitmap.width, 1640)
        XCTAssertEqual(bitmap.height, 2360)
        let scale = CGFloat(bitmap.width) / window.width
        XCTAssertEqual(scale, CGFloat(bitmap.height) / window.height, accuracy: 0.001)
        let pixelRect = CGRect(x: imageFrame.minX * scale, y: imageFrame.minY * scale,
                               width: imageFrame.width * scale, height: imageFrame.height * scale).integral
        XCTAssertTrue(CGRect(x: 0, y: 0, width: CGFloat(bitmap.width),
                             height: CGFloat(bitmap.height)).contains(pixelRect))
        let cover = try XCTUnwrap(bitmap.cropping(to: pixelRect))
        let sha = try rgbaSHA(cover)
        assertFrame(image.frame, imageFrame)
        assertFrame(card.frame, cardFrame)
        let full = XCTAttachment(screenshot: shot)
        full.name = stage + "-full"
        let crop = XCTAttachment(image: UIImage(cgImage: cover))
        crop.name = stage + "-whole-native-image-region"
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = stage + "-accessibility"
        for attachment in [full, crop, hierarchy] { attachment.lifetime = .keepAlways; add(attachment) }
        witnesses.append(["stage": stage, "card_identifier": card.identifier,
                          "card_frame": rect(cardFrame), "native_image_frame": rect(imageFrame),
                          "native_image_count": images.count, "window_frame": rect(window),
                          "full_screen_pixels": [bitmap.width, bitmap.height], "scale": Double(scale),
                          "integral_pixel_rect": rect(pixelRect), "whole_image_rgba_sha256": sha,
                          "crop_policy": "entire actual native Image; no percentage or time-text mask"])
        return ArtworkWitness(cardFrame: cardFrame, imageFrame: imageFrame, pixels: pixelRect, sha: sha)
    }

    private func rgbaSHA(_ image: CGImage) throws -> String {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(image.width),
                                           height: CGFloat(image.height)))
            return true
        }
        XCTAssertTrue(rendered)
        return "\(image.width)x\(image.height):" + SHA256.hash(data: Data(pixels))
            .map { String(format: "%02x", $0) }.joined()
    }

    private func assertFrame(_ actual: CGRect, _ expected: CGRect) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 0.5)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 0.5)
        XCTAssertEqual(actual.width, expected.width, accuracy: 0.5)
        XCTAssertEqual(actual.height, expected.height, accuracy: 0.5)
    }

    private func rect(_ frame: CGRect) -> [String: Double] {
        ["x": Double(frame.minX), "y": Double(frame.minY),
         "width": Double(frame.width), "height": Double(frame.height)]
    }
}
