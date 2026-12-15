#if canImport(UIKit)
import XCTest
import Testing
import PDFKit
import UIKit
@testable import vreader

/// Callback expectations exercise the production debounce and teardown path,
/// including PDFKit's actual currentSelection, without a synthetic text event.
@MainActor
final class ReadrPDFSelectionObserverTests: XCTestCase {
    func testRapidRangeChangesPresentOnlyTheSettledSelection() async throws {
        let (view, first, second) = try fixture()
        let delivered = expectation(description: "Only the latest native selection settles")
        delivered.assertForOverFulfill = true
        let observer = ReadrPDFSelectionObserver(delay: .milliseconds(10)) { snapshot in
            guard let snapshot else { return }
            XCTAssertEqual(snapshot.selectedText, second.string)
            delivered.fulfill()
        }
        view.setCurrentSelection(first, animate: false)
        observer.selectionDidChange(in: view)
        view.setCurrentSelection(second, animate: false)
        observer.selectionDidChange(in: view)
        await fulfillment(of: [delivered], timeout: 1)
        observer.invalidate(notify: false)
    }

    func testClearedSelectionCancelsPendingMenu() async throws {
        let (view, first, _) = try fixture()
        let stale = expectation(description: "Cleared selection cannot present")
        stale.isInverted = true
        let observer = ReadrPDFSelectionObserver(delay: .milliseconds(10)) { snapshot in
            if snapshot != nil { stale.fulfill() }
        }
        view.setCurrentSelection(first, animate: false)
        observer.selectionDidChange(in: view)
        view.clearSelection()
        observer.selectionDidChange(in: view)
        await fulfillment(of: [stale], timeout: 0.08)
    }

    func testDocumentReplacementCancelsOldSelection() async throws {
        let (view, first, _) = try fixture()
        let stale = expectation(description: "Old PDF document cannot present into a new reader")
        stale.isInverted = true
        let observer = ReadrPDFSelectionObserver(delay: .milliseconds(10)) { snapshot in
            if snapshot != nil { stale.fulfill() }
        }
        view.setCurrentSelection(first, animate: false)
        observer.selectionDidChange(in: view)
        view.document = try ReadrPDFSelectionFixture.document(texts: ["Different document"])
        await fulfillment(of: [stale], timeout: 0.08)
    }

    func testDismantleCancelsPendingDelivery() async throws {
        let (view, first, _) = try fixture()
        let stale = expectation(description: "Detached reader cannot present a menu")
        stale.isInverted = true
        let observer = ReadrPDFSelectionObserver(delay: .milliseconds(10)) { snapshot in
            if snapshot != nil { stale.fulfill() }
        }
        view.setCurrentSelection(first, animate: false)
        observer.selectionDidChange(in: view)
        observer.invalidate(notify: false)
        await fulfillment(of: [stale], timeout: 0.08)
    }

    // These drive the real coordinator selector with a real copy-restricted
    // PDFView notification. They do not substitute a fake delivery task.
    func testDeniedCopyCallbackClearsMenuWhileCoordinatorIsMounted() async throws {
        let fixture = try DeniedCopyCoordinatorFixture()
        defer { fixture.close() }
        let coordinator = fixture.coordinator
        let view = fixture.view
        let delivered = expectation(description: "The mounted denied-copy reader clears its menu")
        delivered.assertForOverFulfill = true
        var deliveryCount = 0
        coordinator.onSelectionSettled = { [weak coordinator, weak view] snapshot in
            XCTAssertNil(snapshot)
            XCTAssertFalse(coordinator?.isDismantled ?? true)
            XCTAssertNotNil(view?.window)
            deliveryCount += 1
            delivered.fulfill()
        }

        NotificationCenter.default.post(name: .PDFViewSelectionChanged, object: view)
        XCTAssertEqual(deliveryCount, 0, "The production callback must remain deferred")
        await fulfillment(of: [delivered], timeout: 1)

        XCTAssertEqual(deliveryCount, 1)
        XCTAssertFalse(coordinator.isDismantled)
        XCTAssertTrue(fixture.connection.pdfView === view)
        XCTAssertTrue(view.window === fixture.window)
    }

    func testDeniedCopyCallbackDoesNotClearMenuAfterCoordinatorDismantle() async throws {
        let fixture = try DeniedCopyCoordinatorFixture()
        defer { fixture.close() }
        // Keep this real coordinator alive through the wait and the final
        // assertions: a nil weak self must not manufacture a passing result.
        let coordinator = fixture.coordinator
        let view = fixture.view
        let stale = expectation(description: "A queued callback cannot clear a departed reader's menu")
        stale.isInverted = true
        var deliveryCount = 0
        coordinator.onSelectionSettled = { snapshot in
            XCTAssertNil(snapshot)
            deliveryCount += 1
            stale.fulfill()
        }

        NotificationCenter.default.post(name: .PDFViewSelectionChanged, object: view)
        XCTAssertEqual(deliveryCount, 0, "Dismantle must precede queued delivery")
        PDFViewBridge.dismantleUIView(view, coordinator: coordinator)
        view.removeFromSuperview()
        XCTAssertTrue(coordinator.isDismantled)
        XCTAssertNil(fixture.connection.pdfView)
        XCTAssertNil(view.window)

        await fulfillment(of: [stale], timeout: 0.1)

        XCTAssertEqual(deliveryCount, 0)
        XCTAssertTrue(coordinator.isDismantled)
        XCTAssertTrue(fixture.coordinator === coordinator)
    }

    @MainActor
    private final class DeniedCopyCoordinatorFixture {
        let view: PDFView
        let coordinator: PDFViewBridge.Coordinator
        let connection = ReadrPDFViewConnection()
        let window: UIWindow

        init() throws {
            // Same native empty-user-password permission recipe used by
            // ReadrPDFSemanticPermissionTests; no file import or library record.
            let original = try ReadrPDFSelectionFixture.document(
                texts: ["Native copy-restricted selection lifecycle"])
            let data = try XCTUnwrap(original.dataRepresentation(options: [
                PDFDocumentWriteOption.userPasswordOption: "",
                PDFDocumentWriteOption.ownerPasswordOption: "synthetic-owner-\(UUID().uuidString)",
                PDFDocumentWriteOption.accessPermissionsOption:
                    NSNumber(value: PDFAccessPermissions.allowsContentAccessibility.rawValue)
            ]))
            let document = try XCTUnwrap(PDFDocument(data: data))
            XCTAssertTrue(document.isEncrypted)
            XCTAssertFalse(document.isLocked)
            XCTAssertFalse(document.allowsCopying)
            XCTAssertTrue(document.allowsContentAccessibility)

            let nativeView = ReadrPDFSelectionFixture.view(document: document)
            view = nativeView
            coordinator = PDFViewBridge.Coordinator(readerToken: UUID())
            window = UIWindow(frame: nativeView.bounds)
            coordinator.pdfView = view
            connection.connect(view)
            coordinator.viewConnection = connection

            let host = UIViewController()
            host.view.frame = window.bounds
            host.view.addSubview(view)
            window.rootViewController = host
            window.isHidden = false
            window.layoutIfNeeded()
            XCTAssertTrue(view.window === window)
            XCTAssertTrue(connection.pdfView === view)
            XCTAssertNil(view.currentSelection)
            // Match the bridge's object-scoped selection observer registration.
            NotificationCenter.default.addObserver(coordinator,
                selector: #selector(PDFViewBridge.Coordinator.selectionDidChange(_:)),
                name: .PDFViewSelectionChanged, object: view)
        }

        func close() {
            PDFViewBridge.dismantleUIView(view, coordinator: coordinator)
            coordinator.onSelectionSettled = nil
            view.removeFromSuperview()
            window.isHidden = true
            window.rootViewController = nil
            view.document = nil
        }
    }

    private func fixture() throws -> (PDFView, PDFSelection, PDFSelection) {
        let document = try ReadrPDFSelectionFixture.document(texts: ["First selection", "Latest selection"])
        return (ReadrPDFSelectionFixture.view(document: document),
                try ReadrPDFSelectionFixture.selection(in: document, pages: [0]),
                try ReadrPDFSelectionFixture.selection(in: document, pages: [1]))
    }
}

@MainActor
extension ReadrPDFSelectionObserverTests {
    func testOriginalHebrewCrossLineSelectionCopiesExactNativeText() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.hebrewColumnsDocument()
            let view = views.makeView(document: document)
            let page = try XCTUnwrap(document.page(at: 0))
            let selection = try XCTUnwrap(page.selection(for: CGRect(x: 300, y: 641, width: 292, height: 99)))
            view.setCurrentSelection(selection, animate: false)
            let snapshot = try XCTUnwrap(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
            try assertHebrewCopy(snapshot, native: selection, document: document,
                                 pages: [0], markers: ["58101", "58102"])
        }
    }

    func testOriginalHebrewCrossColumnSelectionCopiesExactNativeText() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.hebrewColumnsDocument()
            let view = views.makeView(document: document)
            let page = try XCTUnwrap(document.page(at: 0))
            let selection = try XCTUnwrap(page.selection(for: CGRect(x: 24, y: 619, width: 564, height: 121)))
            // Require real, distinct line boxes in both columns. A one-column
            // setup should fail even if the two spans happen to copy equally.
            let boxes = selection.selectionsByLine()
                .filter { $0.pages.contains(page) }.map { $0.bounds(for: page) }.filter { !$0.isEmpty }
            XCTAssertGreaterThanOrEqual(boxes.filter { $0.minX > 300 }.count, 2)
            XCTAssertGreaterThanOrEqual(boxes.filter { $0.maxX < 300 }.count, 2)
            view.setCurrentSelection(selection, animate: false)
            let snapshot = try XCTUnwrap(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
            try assertHebrewCopy(snapshot, native: selection, document: document,
                                 pages: [0], markers: ["58101", "58102", "58201", "58202"])
        }
    }

    func testOriginalHebrewCrossPageRefinementKeepsNativeSelectionAndCopiesExactText() async throws {
        try await withAsyncPDFKitTestViews { views in
            let (document, view, initial, refined, expected) = try autoreleasepool {
                let document = try ReadrPDFSelectionFixture.hebrewColumnsDocument()
                let view = views.makeView(document: document)
                view.displayMode = .singlePageContinuous
                let window = views.mount(view)
                XCTAssertTrue(view.window === window)

                let first = try XCTUnwrap(document.page(at: 0))
                let second = try XCTUnwrap(document.page(at: 1))
                let initial = try XCTUnwrap(first.selection(for: CGRect(x: 300, y: 680, width: 292, height: 60)))
                XCTAssertTrue(try XCTUnwrap(initial.string).contains("58101"))
                XCTAssertEqual(document.pageCount, 3)
                XCTAssertGreaterThan(second.numberOfCharacters, 1)
                let refined = try XCTUnwrap(document.selection(from: first, atCharacterIndex: 0,
                    to: second, atCharacterIndex: second.numberOfCharacters - 1))
                let expected = try XCTUnwrap(refined.string)
                XCTAssertFalse(expected.utf16.elementsEqual(try XCTUnwrap(initial.string).utf16))
                return (document, view, initial, refined, expected)
            }

            let settled = expectation(description: "The refined native range settles once")
            settled.assertForOverFulfill = true
            var observed: ReadrPDFSelectionSnapshot?
            let observer = ReadrPDFSelectionObserver(delay: .milliseconds(10)) { snapshot in
                guard let snapshot else { return }
                observed = snapshot
                settled.fulfill()
            }
            defer {
                observer.invalidate(notify: false)
                observed = nil
            }

            autoreleasepool {
                view.setCurrentSelection(initial, animate: false)
                observer.selectionDidChange(in: view)
                view.setCurrentSelection(refined, animate: false)
                observer.selectionDidChange(in: view)
            }
            await fulfillment(of: [settled], timeout: 1)

            try autoreleasepool {
                let snapshot = try XCTUnwrap(observed)
                try assertHebrewCopy(snapshot, native: refined, document: document, pages: [0, 1],
                    markers: ["58101", "58102", "58103", "58201", "58202", "58203", "58301", "58302", "58401", "58402"])
                let current = try XCTUnwrap(view.currentSelection, "Settling and Copy must preserve PDFKit's selection")
                XCTAssertTrue(try XCTUnwrap(current.string).utf16.elementsEqual(expected.utf16))
                for index in [0, 1] {
                    let page = try XCTUnwrap(document.page(at: index))
                    let count = refined.numberOfTextRanges(on: page)
                    XCTAssertEqual(current.numberOfTextRanges(on: page), count)
                    for part in 0..<min(count, current.numberOfTextRanges(on: page)) {
                        XCTAssertEqual(current.range(at: part, on: page), refined.range(at: part, on: page))
                    }
                }
            }
        }
    }

    private func assertHebrewCopy(
        _ snapshot: ReadrPDFSelectionSnapshot, native: PDFSelection, document: PDFDocument,
        pages: [Int], markers: Set<String>
    ) throws {
        let expected = try XCTUnwrap(native.string)
        let allMarkers = ["58101", "58102", "58103", "58201", "58202", "58203",
                          "58301", "58302", "58401", "58402", "58501"]
        for marker in allMarkers {
            XCTAssertEqual(expected.components(separatedBy: marker).count - 1, markers.contains(marker) ? 1 : 0,
                           "Check inclusion and multiplicity of the fixture line \(marker)")
        }
        XCTAssertTrue(expected.unicodeScalars.contains {
            (0x0590...0x05FF).contains($0.value) && $0.properties.generalCategory == .nonspacingMark
        }, "The native selection must include Hebrew marks")
        XCTAssertEqual(snapshot.nativeSelection.pages.map { document.index(for: $0) }.sorted(), pages)
        XCTAssertTrue(snapshot.selectedText.utf16.elementsEqual(expected.utf16))
        for index in pages {
            let page = try XCTUnwrap(document.page(at: index))
            let bounds = native.bounds(for: page)
            XCTAssertFalse(bounds.isEmpty)
            XCTAssertEqual(snapshot.nativeSelection.bounds(for: page), bounds)
        }
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        let payload = SelectionPopoverRequestPayload.tokenBacked(
            text: snapshot.selectedText, requestToken: UUID(), readerToken: UUID()
        )
        let result = SelectionPopoverActionRouter.route(action: .copy, payload: payload,
            notificationCenter: NotificationCenter(), copyText: { pasteboard.string = $0 })
        XCTAssertEqual(result, .completed)
        let pasted = try XCTUnwrap(pasteboard.string)
        XCTAssertTrue(pasted.utf16.elementsEqual(expected.utf16),
                      "The named UIKit pasteboard must preserve every UTF-16 unit of the native range")
    }
}
#endif
