#if canImport(UIKit)
import XCTest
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
#endif
