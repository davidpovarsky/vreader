#if canImport(UIKit)
import XCTest
import PDFKit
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

    private func fixture() throws -> (PDFView, PDFSelection, PDFSelection) {
        let document = try ReadrPDFSelectionFixture.document(texts: ["First selection", "Latest selection"])
        return (ReadrPDFSelectionFixture.view(document: document),
                try ReadrPDFSelectionFixture.selection(in: document, pages: [0]),
                try ReadrPDFSelectionFixture.selection(in: document, pages: [1]))
    }
}
#endif
