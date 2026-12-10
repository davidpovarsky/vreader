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

/// Versioned successor of the single fresh-picker companion. The original
/// failed UI144 test and passing existing-cover continuation remain unchanged.
/// Requires actual owned fixture bindings; no fixture or native result is assumed.
@MainActor
final class ReadrFreshManualCoverAcceptanceTests: XCTestCase {
    private var app: XCUIApplication!
    private var witnesses: [[String: Any]] = []
    private let fingerprint =
        "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
    private let assetSHA =
        "e5eaf0751d7b496902fe782a93b32a70b1a784709d0785102c5328dc9186f6da"
    private let expectedJPEG =
        "a7823307df56a4ee46efa6584844f9fcf11beb129cb44dbe9565484b78dfe6b0"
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
                "scope": "REAL_PHOTOS_CANCEL_REOPEN_AND_NATIVE_IMAGE_ACCEPTANCE_COMPANION_V2",
                "canonical_fingerprint": testCase.fingerprint,
                "selected_asset_source_sha256": testCase.assetSHA,
                "expected_host_created_jpeg_sha256": testCase.expectedJPEG,
                "no_seed_reset_import_or_direct_cover_write": true,
                "reader_entry": "PLANNED_REAL_UI_ROUTE_SEE_ACTUAL_STAGE_WITNESSES",
                "original_UI144_failure": "PRESERVED_SEPARATELY_0_OF_1",
                "host_fresh_absence_created_jpeg_and_qualified_reader_deltas": "REQUIRED_SEPARATELY",
                "native_delayed_selection_or_cross_book_retarget": "NOT_EXERCISED_OPEN",
                "details_in_sheet_artwork_refresh": "NOT_ASSERTED_OPEN",
                "visual_review": "REQUIRES_ACTUAL_SCREENSHOT_REVIEW",
                "witnesses": testCase.witnesses
            ], options: [.prettyPrinted, .sortedKeys])
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = "manual-cover-fresh-picker-native-image-companion-v2.json"
            attachment.lifetime = .keepAlways
            testCase.add(attachment)
            if let app = testCase.app {
                testCase.readrCapture(app, "manual-cover-fresh-picker-companion-end")
                if (testCase.testRun?.failureCount ?? 0) == 0 { app.terminate() }
            }
        }
    }

    func testFreshPhotosSelectionPreservesNativeArtworkAcrossSixSurfacesAndRelaunch() async throws {
        let environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(environment["READR_LOCAL_COVER_FIXTURE_ISOLATED"], "1")
        XCTAssertEqual(environment["READR_MANUAL_COVER_INPUT_SHA256"], assetSHA,
                       "Host must verify the exact real Photos source asset and fresh data baseline")
        XCTAssertEqual(environment["READR_MANUAL_COVER_EXPECTED_JPEG_SHA256"], expectedJPEG)
        let fixture = try loadRuntimeFixture(environment)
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
        let before = try await captureArtwork(
            libraryCard(grid: true), stage: "fresh-before-cancel-all-books-grid")

        // Cancel, then reopen the very same Library book without changing it.
        // The reopened Library picker is cancelled so the one actual selection
        // can independently prove its explicitly bound delivery route below.
        openLibraryPicker(stage: "library-first-presentation")
        try await cancelActualPicker(fixture, stage: "library-first-cancel")
        try await requireUnchangedLibraryArtwork(before, stage: "library-after-first-cancel")
        openLibraryPicker(stage: "library-same-book-reopen")
        try await cancelActualPicker(fixture, stage: "library-reopened-cancel")
        try await requireUnchangedLibraryArtwork(before, stage: "library-after-reopened-cancel")

        // Genuine reader navigation may update reading/session telemetry.
        // Its qualified host diff is required; do not claim all DB rows unchanged.
        try await openReaderBookDetails()
        let details = component("bookDetailsSheet")
        let pencil = component("bookDetailsCoverSwap")
        XCTAssertTrue(pencil.waitForHittable(timeout: 8))
        XCTAssertTrue(["Add cover", "Replace cover"].contains(pencil.label))
        let pencilLabel = pencil.label
        let pencilFrame = pencil.frame
        readrCapture(app, "manual-cover-details-before-cancel")
        pencil.tap()
        try await cancelActualPicker(fixture, stage: "details-first-cancel")
        XCTAssertTrue(details.waitForHittable(timeout: 10))
        let reopenedPencil = component("bookDetailsCoverSwap")
        XCTAssertTrue(reopenedPencil.waitForHittable(timeout: 8))
        XCTAssertEqual(reopenedPencil.label, pencilLabel)
        assertFrame(reopenedPencil.frame, pencilFrame)
        readrCapture(app, "manual-cover-details-after-cancel-same-book")
        witnesses.append([
            "stage": "details-cancel-returned-to-same-reader-book",
            "originating_library_identifier": "bookCard_" + fingerprint,
            "details_identifier": details.identifier,
            "pencil_identifier": reopenedPencil.identifier,
            "pencil_label_before_and_after": pencilLabel,
            "pencil_frame_before_and_after": rect(pencilFrame),
            "reader_or_book_navigation_between_cancel_and_reopen": false
        ])
        reopenedPencil.tap()
        let asset: XCUIElement
        switch fixture.deliveryRoute {
        case .bookDetails:
            asset = try await requireActualPicker(
                fixture, stage: "details-same-book-reopen-before-selection")
        case .library:
            // A separate fresh invocation proves Library-host success without
            // selecting identical bytes twice or deleting an existing cover.
            try await cancelActualPicker(fixture, stage: "details-reopened-cancel")
            XCTAssertTrue(details.waitForHittable(timeout: 10))
            XCTAssertEqual(component("bookDetailsCoverSwap").label, pencilLabel)
            readrCapture(app, "manual-cover-details-after-reopened-cancel")
            dismissDetailsAndReturnToLibrary(details)
            try await requireUnchangedLibraryArtwork(
                before, stage: "library-after-both-cancel-reopen-routes")
            openLibraryPicker(stage: "library-bound-fresh-delivery")
            asset = try await requireActualPicker(
                fixture, stage: "library-bound-fresh-delivery-before-selection")
        }
        let assetShot = XCTAttachment(screenshot: asset.screenshot())
        assetShot.name = "manual-cover-exact-observed-asset-crop"
        assetShot.lifetime = .keepAlways
        add(assetShot)
        witnesses.append([
            "stage": "selected-system-asset", "identifier": asset.identifier,
            "label": asset.label, "frame_points": rect(asset.frame),
            "source_filename": fixture.photosAssetSourceFilename,
            "source_path": fixture.photosAssetSourcePath, "source_sha256": assetSHA,
            "selection_route": fixture.deliveryRoute.rawValue,
            "selection_policy": "unique observed Image identifier and exact bound label, never index"
        ])
        asset.tap()
        XCTAssertTrue(nativePickers.firstMatch.waitForDisappearance(timeout: 20),
                      "Single-selection PhotosPicker must finish through the real product route")
        if fixture.deliveryRoute == .bookDetails {
            XCTAssertTrue(details.waitForHittable(timeout: 10))
            // Picker dismissal is not image-write completion. This is only a
            // diagnostic Details capture; in-sheet artwork refresh stays OPEN.
            readrCapture(app, "manual-cover-details-after-picker-dismissal-diagnostic")
            witnesses.append([
                "stage": "details-after-picker-dismissal-diagnostic",
                "in_sheet_artwork_readiness": "NOT_ASSERTED_OPEN"
            ])
            dismissDetailsAndReturnToLibrary(details)
        }
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrShowAllBooks(in: app)
        let changed = libraryCard(grid: true)
        let deadline = ContinuousClock.now.advanced(by: .seconds(20))
        var lastChanged: ArtworkWitness?
        var consecutiveStableSamples = 0
        var sampleNumber = 0
        repeat {
            sampleNumber += 1
            let sample = try await captureArtwork(
                changed, stage: "fresh-selection-settle-" + String(sampleNumber))
            assertFrame(sample.cardFrame, before.cardFrame)
            assertFrame(sample.imageFrame, before.imageFrame)
            XCTAssertEqual(sample.pixels, before.pixels)
            if sample.sha != before.sha {
                consecutiveStableSamples = sample.sha == lastChanged?.sha
                    ? consecutiveStableSamples + 1 : 1
                lastChanged = sample
                if consecutiveStableSamples >= 4 { break }
            } else {
                lastChanged = nil
                consecutiveStableSamples = 0
            }
        } while ContinuousClock.now < deadline
        XCTAssertGreaterThanOrEqual(consecutiveStableSamples, 4,
                                    "The actual cover Image must change and settle after Photos selection")
        let selectedArtwork = try XCTUnwrap(lastChanged)
        XCTAssertNotEqual(selectedArtwork.sha, before.sha)
        requireExistingCoverAction(grid: true, stage: "fresh-selection-manual-file-action")

        let initial = try await captureSurfaces(epoch: "fresh-manual")
        XCTAssertEqual(Set(initial.keys), Set([
            "all-books-grid", "all-books-list", "pdfs-grid", "pdfs-list",
            "home-continue", "home-recent"
        ]))
        XCTAssertEqual(try XCTUnwrap(initial["all-books-grid"]).sha, selectedArtwork.sha)
        for key in ["all-books-list", "pdfs-list"] {
            XCTAssertEqual(try XCTUnwrap(initial[key]).sha, verifiedListArtwork,
                           "Require the previously verified selected artwork, not a stable placeholder")
        }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.launchArguments.contains("--reset-preferences"))
        let reopened = try await captureSurfaces(epoch: "fresh-relaunch")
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
        requireExistingCoverAction(grid: originalWasGrid, stage: "fresh-relaunch-original-mode-restored")
        XCTAssertEqual(libraryBooks.element.identifier,
                       (originalWasGrid ? "bookCard_" : "bookRow_") + fingerprint)
        witnesses.append(["stage": "completed", "fresh_system_picker_selection": true,
                          "actual_picker_presentations": fixture.deliveryRoute == .bookDetails ? 4 : 5,
                          "actual_cancel_actions": fixture.deliveryRoute == .bookDetails ? 3 : 4,
                          "fresh_delivery_route": fixture.deliveryRoute.rawValue,
                          "library_same_book_reopen": true, "details_same_book_reopen": true,
                          "real_reader_entry": true, "actual_photo_selections": 1,
                          "native_delayed_delivery": "NOT_EXERCISED_OPEN",
                          "six_surface_pairs": 6, "actual_native_image_regions_only": true,
                          "original_mode_restored": originalWasGrid ? "grid" : "list",
                          "remove_cover_action_invoked": false])
    }


    /// Required actual host/AX binding. This is not a seeded fixture or an
    /// assertion that the host evidence has already been collected.
    private enum DeliveryRoute: String, Decodable {
        case library
        case bookDetails = "book-details"
    }

    private struct RuntimeFixture: Decodable {
        let schema: String
        let deliveryRoute: DeliveryRoute
        let runID: String
        let ownedDeviceUDID: String
        let appBundleIdentifier: String
        let appDataContainer: String
        let appContainerReceiptSHA256: String
        let sourceHead: String
        let productReceiptSHA256: String
        // Immutable selected/relocated plan before the two runtime-binding
        // environment additions. The final executed-plan hash stays external.
        let selectedXCTestRunTemplateSHA256: String
        let bookSourcePath: String
        let bookSourceSHA256: String
        let bookSourceBytes: Int
        let bookFingerprint: String
        let photosAssetSourcePath: String
        let photosAssetSourceFilename: String
        let photosAssetSourceSHA256: String
        let photosAssetCount: Int
        let photosAssetLabel: String
        let photosAXReceiptSHA256: String
        let cancelButtonIdentifier: String
        let cancelButtonLabel: String
        let freshHostBeforeReceiptSHA256: String
    }

    private func loadRuntimeFixture(_ environment: [String: String]) throws -> RuntimeFixture {
        let json = try XCTUnwrap(environment["READR_MANUAL_COVER_RUNTIME_BINDING_JSON"],
                                "ROOT must bind an actually observed owned fixture; no historical defaults")
        let bytes = Data(json.utf8)
        let expectedSHA = try XCTUnwrap(environment["READR_MANUAL_COVER_RUNTIME_BINDING_SHA256"])
        let actualSHA = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(actualSHA, expectedSHA, "Bind the exact immutable runtime JSON bytes")
        let fixture = try JSONDecoder().decode(RuntimeFixture.self, from: bytes)
        XCTAssertEqual(fixture.schema, "readr-fresh-manual-cover-runtime-v3")
        for value in [
            fixture.runID, fixture.ownedDeviceUDID, fixture.appBundleIdentifier,
            fixture.appDataContainer, fixture.bookSourcePath, fixture.photosAssetSourcePath,
            fixture.photosAssetSourceFilename, fixture.photosAssetLabel
        ] {
            XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertNotEqual(value.lowercased(), "null")
            XCTAssertFalse(value.contains("<"), "A template is not a runtime binding")
        }
        for value in [
            fixture.appContainerReceiptSHA256, fixture.productReceiptSHA256,
            fixture.selectedXCTestRunTemplateSHA256, fixture.photosAXReceiptSHA256,
            fixture.freshHostBeforeReceiptSHA256, expectedSHA
        ] {
            XCTAssertEqual(value.count, 64)
            XCTAssertTrue(value.allSatisfy { "0123456789abcdef".contains($0) })
        }
        XCTAssertEqual(fixture.sourceHead.count, 40)
        XCTAssertTrue(fixture.sourceHead.allSatisfy { "0123456789abcdef".contains($0) })
        XCTAssertNotNil(UUID(uuidString: fixture.ownedDeviceUDID))
        XCTAssertEqual(fixture.bookFingerprint, fingerprint)
        XCTAssertEqual(fixture.bookSourceSHA256,
                       "13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3")
        XCTAssertEqual(fixture.bookSourceBytes, 103793)
        XCTAssertEqual(fixture.photosAssetSourceSHA256, assetSHA)
        XCTAssertGreaterThan(fixture.photosAssetCount, 0)
        XCTAssertFalse(fixture.cancelButtonIdentifier.isEmpty && fixture.cancelButtonLabel.isEmpty,
                       "Bind the actual observed native cancel Button, including any empty identifier")
        for path in [fixture.appDataContainer, fixture.bookSourcePath, fixture.photosAssetSourcePath] {
            XCTAssertTrue(path.hasPrefix("/"))
            XCTAssertEqual(URL(fileURLWithPath: path).standardizedFileURL.path, path)
        }
        XCTAssertEqual(URL(fileURLWithPath: fixture.bookSourcePath).lastPathComponent,
                       "readr-text-40-pages.pdf")
        XCTAssertEqual(URL(fileURLWithPath: fixture.photosAssetSourcePath).lastPathComponent,
                       fixture.photosAssetSourceFilename)
        let container = URL(fileURLWithPath: fixture.appDataContainer)
        XCTAssertNotNil(UUID(uuidString: container.lastPathComponent))
        XCTAssertTrue(container.deletingLastPathComponent().path.hasSuffix(
            "/Devices/" + fixture.ownedDeviceUDID + "/data/Containers/Data/Application"))
        // Actual product/plan/container identity is joined by the required host
        // receipts. These parameters do not replace those primary observations.
        let binding = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        binding.name = "manual-cover-actual-runtime-binding.json"
        binding.lifetime = .keepAlways
        add(binding)
        witnesses.append([
            "stage": "runtime-binding", "binding_sha256": actualSHA,
            "fresh_delivery_route": fixture.deliveryRoute.rawValue,
            "run_id": fixture.runID, "owned_device_udid": fixture.ownedDeviceUDID,
            "actual_app_bundle_id": fixture.appBundleIdentifier,
            "actual_app_container": fixture.appDataContainer,
            "book_source_path": fixture.bookSourcePath,
            "book_source_sha256": fixture.bookSourceSHA256,
            "asset_count_bound_from_actual_ax": fixture.photosAssetCount,
            "asset_label_bound_from_actual_ax": fixture.photosAssetLabel,
            "host_receipt_verification": "REQUIRED_SEPARATELY_NOT_PROVEN_BY_PARAMETERS"
        ])
        return fixture
    }

    private var nativePickers: XCUIElementQuery {
        app.scrollViews.matching(identifier: "photosView_content_scroll_view")
    }

    private func librarySetCoverAction(stage: String) -> XCUIElement {
        XCTAssertFalse(nativePickers.firstMatch.exists)
        libraryCard(grid: true).press(forDuration: 1.2)
        let action = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "photo", "Set Cover"))
        XCTAssertTrue(action.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(action.count, 1)
        XCTAssertEqual(action.element.label, "Set Cover")
        XCTAssertTrue(action.element.isEnabled)
        XCTAssertFalse(app.buttons.matching(NSPredicate(
            format: "label == %@", "Remove Cover")).firstMatch.exists,
                       "No existing manual cover or previous partial attempt is permitted")
        readrCapture(app, "manual-cover-" + stage + "-set-cover-menu")
        return action.element
    }

    private func openLibraryPicker(stage: String) {
        librarySetCoverAction(stage: stage).tap()
    }

    private func requireActualPicker(
        _ fixture: RuntimeFixture, stage: String
    ) async throws -> XCUIElement {
        XCTAssertTrue(nativePickers.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(nativePickers.count, 1)
        let assets = nativePickers.element.images.matching(identifier: "PXGGridLayout-Info")
        let selected = assets.matching(NSPredicate(format: "label == %@", fixture.photosAssetLabel))
        let ready = await readrWaitUntil(timeout: 15) {
            assets.count == fixture.photosAssetCount && selected.count == 1
        }
        readrCapture(app, "manual-cover-" + stage + "-actual-native-picker")
        XCTAssertTrue(ready, "Require the fresh observed asset count and one exact bound label")
        XCTAssertEqual(assets.count, fixture.photosAssetCount)
        XCTAssertEqual(selected.count, 1, "Never choose an arbitrary first photo")
        let asset = selected.element
        XCTAssertEqual(asset.identifier, "PXGGridLayout-Info")
        XCTAssertEqual(asset.label, fixture.photosAssetLabel)
        XCTAssertTrue(asset.waitForHittable(timeout: 8))
        witnesses.append([
            "stage": stage, "picker_identifier": nativePickers.element.identifier,
            "actual_asset_count": assets.count, "actual_unique_label_matches": selected.count,
            "actual_asset_identifier": asset.identifier, "actual_asset_label": asset.label,
            "actual_asset_frame": rect(asset.frame),
            "bound_photos_ax_receipt_sha256": fixture.photosAXReceiptSHA256
        ])
        return asset
    }

    private func cancelActualPicker(_ fixture: RuntimeFixture, stage: String) async throws {
        _ = try await requireActualPicker(fixture, stage: stage)
        // Identifier and label are required actual AX observations. There is
        // no hardcoded Cancel label, assumed identifier, or coordinate fallback.
        let actions = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label == %@",
            fixture.cancelButtonIdentifier, fixture.cancelButtonLabel))
        XCTAssertTrue(actions.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(actions.count, 1)
        XCTAssertTrue(actions.element.isEnabled)
        witnesses.append([
            "stage": stage + "-actual-cancel-action",
            "identifier": actions.element.identifier, "label": actions.element.label,
            "frame_points": rect(actions.element.frame),
            "selected_any_asset_in_this_presentation": false
        ])
        actions.element.tap()
        XCTAssertTrue(nativePickers.firstMatch.waitForDisappearance(timeout: 15),
                      "Real native cancellation must finish before the same-book retry")
    }

    private func requireUnchangedLibraryArtwork(
        _ before: ArtworkWitness, stage: String
    ) async throws {
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        let after = try await captureArtwork(libraryCard(grid: true), stage: stage)
        assertFrame(after.cardFrame, before.cardFrame)
        assertFrame(after.imageFrame, before.imageFrame)
        XCTAssertEqual(after.pixels, before.pixels)
        XCTAssertEqual(after.sha, before.sha, "Cancelling must retain the same visible book artwork")
        let setCover = librarySetCoverAction(stage: stage + "-manual-absence")
        component("readrLibraryTitle").tap()
        XCTAssertTrue(setCover.waitForDisappearance(timeout: 5))
        witnesses.append([
            "stage": stage + "-unchanged-visible-book",
            "book_identifier": "bookCard_" + fingerprint, "library_book_count": libraryBooks.count,
            "whole_native_artwork_unchanged": true, "remove_cover_action_absent": true,
            "intermediate_on_disk_absence": "NOT_INFERRED_FROM_UI_HOST_CHECK_REQUIRED_IF_CLAIMED"
        ])
    }

    private func openReaderBookDetails() async throws {
        let book = libraryCard(grid: true)
        let bookIdentifier = book.identifier
        XCTAssertEqual(bookIdentifier, "bookCard_" + fingerprint)
        book.tap()
        readrRevealChrome(in: app)
        let ready = await readrWaitUntil(timeout: 30) {
            self.app.staticTexts["pdfPageIndicator"].exists
                || self.app.staticTexts["pdfReadingPageLabel"].exists
        }
        XCTAssertTrue(ready)
        let page = app.staticTexts["pdfPageIndicator"].exists
            ? app.staticTexts["pdfPageIndicator"] : app.staticTexts["pdfReadingPageLabel"]
        let pageLabel = page.label
        let pageNumbers = pageLabel.split(whereSeparator: { !$0.isNumber })
        XCTAssertEqual(pageNumbers.last.map { String($0) }, "40",
                       "Require the final numeric page-count token; 140 or 240 must not satisfy 40")
        let loading = app.descendants(matching: .any).matching(identifier: "pdfReaderLoading").firstMatch
        XCTAssertTrue(loading.waitForDisappearance(timeout: 30))
        for identifier in ["pdfReaderError", "pdfPasswordField",
                           "fingerprintErrorView", "unsupportedFormatView"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: identifier).firstMatch.exists)
        }
        readrCapture(app, "manual-cover-same-canonical-pdf-reader")
        // ReaderTopChrome explicitly supplies accessibilityLabel("More").
        // Record its actual resolved identifier; do not invent the slot's ID.
        readrRevealChrome(in: app)
        let more = app.buttons.matching(NSPredicate(format: "label == %@", "More"))
        XCTAssertTrue(more.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(more.count, 1)
        witnesses.append([
            "stage": "reader-entry", "originating_library_identifier": bookIdentifier,
            "actual_page_indicator": pageLabel, "actual_more_identifier": more.element.identifier,
            "actual_more_label": more.element.label, "real_reader_entry": true
        ])
        more.element.tap()
        let popover = component("readerMorePopover")
        let rows = popover.descendants(matching: .any).matching(identifier: "readerMoreBookDetails")
        XCTAssertTrue(rows.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(rows.count, 1)
        readrCapture(app, "manual-cover-reader-more-book-details-route")
        rows.element.tap()
        XCTAssertTrue(popover.waitForDisappearance(timeout: 10))
        XCTAssertTrue(component("bookDetailsSheet").waitForHittable(timeout: 15))
    }

    private func dismissDetailsAndReturnToLibrary(_ details: XCUIElement) {
        // This sheet does not supply ReaderSheetChrome.onClose. Its actual
        // source documents swipe-down; no nonexistent Close control is assumed.
        details.swipeDown()
        XCTAssertTrue(details.waitForDisappearance(timeout: 10))
        readrRevealChrome(in: app)
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrShowAllBooks(in: app)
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
