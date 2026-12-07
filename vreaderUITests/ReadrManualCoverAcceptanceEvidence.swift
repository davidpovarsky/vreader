import XCTest
import UIKit
import CryptoKit

@MainActor
extension ReadrManualCoverAcceptanceTests {
    var libraryBooks: XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    func component(_ identifier: String) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 15), identifier)
        XCTAssertEqual(matches.count, 1, "Exact existing component: " + identifier)
        return matches.element
    }

    func libraryCard(grid: Bool) -> XCUIElement {
        XCTAssertTrue(libraryBooks.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(libraryBooks.count, 1, "Keep the existing single canonical PDF")
        let identifier = (grid ? "bookCard_" : "bookRow_") + fingerprint
        if !app.buttons[identifier].exists {
            readrTapLibraryAction("viewModeToggle", in: app)
        }
        let cards = app.buttons.matching(identifier: identifier)
        XCTAssertTrue(cards.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.element.identifier, identifier)
        XCTAssertEqual(libraryBooks.count, 1)
        return cards.element
    }

    func homeCard(prefix: String, shelf: String) -> XCUIElement {
        let home = component("readrHomeView")
        let rail = component(shelf)
        // Proven Other wrappers: retain exact ID uniqueness without Button-only lookup.
        let cards = rail.descendants(matching: .any).matching(identifier: prefix + fingerprint)
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(cards.count, 1)
        let card = cards.element
        for _ in 0..<6 {
            if card.isHittable && home.frame.contains(card.frame) { break }
            if prefix == "continueCard_" { home.swipeDown() } else { home.swipeUp() }
        }
        XCTAssertTrue(card.waitForHittable(timeout: 5))
        XCTAssertTrue(home.frame.contains(card.frame), "Capture the whole existing card")
        return card
    }

    func captureManualSurfaces(epoch: String) async throws -> [String: CardWitness] {
        var result: [String: CardWitness] = [:]
        for (destination, title, key) in [
            ("readrSidebarLibrary", "All Books", "all-books"),
            ("readrSidebarPDFs", "PDFs", "pdfs")
        ] {
            readrSelectSidebarDestination(destination, in: app)
            XCTAssertEqual(component("readrLibraryTitle").label, title)
            for grid in [true, false] {
                let card = libraryCard(grid: grid)
                try await requireStableFrame(card, expected: card.frame)
                let name = key + (grid ? "-grid" : "-list")
                result[name] = try captureManualCard(card, stage: epoch + "-" + name)
            }
        }
        readrSelectSidebarDestination("readrSidebarHome", in: app)
        for (prefix, shelf, key) in [
            ("continueCard_", "continueReadingRail", "home-continue"),
            ("recentCard_", "recentlyAddedRail", "home-recent")
        ] {
            let card = homeCard(prefix: prefix, shelf: shelf)
            try await requireStableFrame(card, expected: card.frame)
            result[key] = try captureManualCard(card, stage: epoch + "-" + key)
        }
        return result
    }

    func assertSameFrame(_ actual: CGRect, _ expected: CGRect) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 1)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 1)
        XCTAssertEqual(actual.width, expected.width, accuracy: 1)
        XCTAssertEqual(actual.height, expected.height, accuracy: 1)
    }

    func requireStableFrame(_ card: XCUIElement, expected: CGRect) async throws {
        for _ in 0..<8 {
            try await Task.sleep(for: .milliseconds(250))
            assertSameFrame(card.frame, expected)
        }
    }

    /// A diagnostic sample of native card-body pixels, not an inferred cover-only AX frame.
    /// Excludes the lower25%, including the observed changing Continue "Just now" footer.
    func cardBodySHA(_ screenshot: XCUIScreenshot) throws -> String {
        let source = try XCTUnwrap(screenshot.image.cgImage)
        let width = source.width
        let height = max(1, Int((Double(source.height) * 0.75).rounded(.down)))
        let body = try XCTUnwrap(source.cropping(to: CGRect(
            x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))))
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.interpolationQuality = .none
            context.draw(body, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
            return true
        }
        XCTAssertTrue(rendered)
        let digest = SHA256.hash(data: Data(pixels)).map { String(format: "%02x", $0) }.joined()
        return "\(width)x\(height):" + digest
    }

    func captureManualCard(_ card: XCUIElement, stage: String) throws -> CardWitness {
        XCTAssertTrue(card.waitForHittable(timeout: 10))
        let frame = card.frame
        XCTAssertFalse(frame.isEmpty)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.contains(frame))
        let fullShot = XCUIScreen.main.screenshot()
        let cardShot = card.screenshot()
        let bitmap = try XCTUnwrap(cardShot.image.cgImage)
        let bodySHA = try cardBodySHA(cardShot)
        assertSameFrame(card.frame, frame)
        for (name, shot) in [(stage + "-full", fullShot), (stage + "-exact-card-crop", cardShot)] {
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = stage + "-accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        witnesses.append([
            "stage": stage, "identifier": card.identifier, "fingerprint": fingerprint,
            "frame_points": rect(frame), "frame_after_capture_points": rect(card.frame),
            "window_frame_points": rect(window), "native_card_pixels": [bitmap.width, bitmap.height],
            "crop_method": "XCUIElement.screenshot", "body_sample": "top75percent-native-card",
            "body_rgba_sha256": bodySHA,
            "card_png_sha256": SHA256.hash(data: cardShot.pngRepresentation)
                .map { String(format: "%02x", $0) }.joined()
        ])
        return CardWitness(frame: frame, bodySHA: bodySHA)
    }

    func rect(_ frame: CGRect) -> [String: Double] {
        ["x": Double(frame.minX), "y": Double(frame.minY),
         "width": Double(frame.width), "height": Double(frame.height)]
    }

    func attachManualEvidence() throws {
        let evidence: [String: Any] = [
            "scope": "REAL_PHOTOS_PICKER_SELECTION_EXISTING_LIBRARY_AND_RELAUNCH",
            "canonical_fingerprint": fingerprint, "selected_asset_label": assetLabel,
            "selected_asset_filename": "IMG_0007.PNG", "selected_asset_source_sha256": assetSHA,
            "no_seed_reset_import_reader_open_or_direct_cover_write": true,
            "visual_subject_acceptance": "REQUIRES_NATIVE_SCREENSHOT_REVIEW",
            "host_custom_jpeg_and_existing_pdf_note_sessions_witness": "REQUIRED_SEPARATELY",
            "card_pixel_assertions": "manual-change-and-same-top75-body-after-relaunch",
            "witnesses": witnesses
        ]
        let data = try JSONSerialization.data(
            withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "manual-cover-real-picker-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
