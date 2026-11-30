import Testing
import Foundation
@testable import vreader

@Suite("Readr native sheet lifecycle")
struct ReadrNativeSheetLifecycleTests {
    private struct Item: Identifiable, Equatable { let id = UUID(); var text: String }

    @Test func replacementWaitsForActualDismissalAndOnlyLatestQueuedItemOpens() {
        var sheets = ReadrNativeSheetLifecycle<Item>()
        let first = Item(text: "A"), second = Item(text: "B"), latest = Item(text: "C")
        sheets.present(first)
        sheets.present(second)
        #expect(sheets.item == nil)
        #expect(sheets.active == first)
        #expect(sheets.isDismissing)
        sheets.present(latest)
        // A stale close from A cannot discard the queued newer request.
        sheets.dismiss(id: first.id)
        #expect(sheets.didDismiss() == first)
        #expect(sheets.active == latest)
        #expect(sheets.item == latest)
        #expect(!sheets.isDismissing)
    }

    @Test func samePresentationUpdatesInPlaceAndStaleCloseCannotDismissNewSheet() {
        var sheets = ReadrNativeSheetLifecycle<Item>()
        var first = Item(text: "A")
        sheets.present(first)
        first.text = "Edited A"
        sheets.present(first)
        #expect(sheets.item == first)
        #expect(!sheets.isDismissing)
        sheets.dismiss(id: first.id)
        var lateEdit = first
        lateEdit.text = "Late edit during dismissal"
        sheets.present(lateEdit)
        #expect(sheets.didDismiss() == first)
        #expect(sheets.active == nil)
        let next = Item(text: "B")
        sheets.present(next)
        sheets.dismiss(id: first.id)
        #expect(sheets.item == next)
    }

    @Test func cancelledReaderDiscardsQueuedReopenAndDuplicateCompletionIsInert() {
        var sheets = ReadrNativeSheetLifecycle<Item>()
        let first = Item(text: "A")
        sheets.present(first)
        sheets.present(Item(text: "B"))
        sheets.cancelAll()
        #expect(sheets.didDismiss() == first)
        #expect(sheets.item == nil)
        #expect(sheets.active == nil)
        #expect(sheets.didDismiss() == nil)
    }
}
