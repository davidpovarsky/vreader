#if canImport(UIKit)
import Testing
import Foundation
@testable import vreader

@Suite("Readr token-backed selection")
@MainActor
struct ReadrTokenBackedSelectionTests {
    @Test func postingPreservesTextAndTokenWithoutInventingOffsets() {
        let center = NotificationCenter()
        let token = UUID()
        let text = " שָׁלוֹם 🌍\nExact text "
        nonisolated(unsafe) var payload: SelectionPopoverRequestPayload?
        let observer = center.addObserver(forName: .readerSelectionPopoverRequested,
            object: nil, queue: nil) { payload = SelectionPopoverRequest.payload(from: $0) }
        defer { center.removeObserver(observer) }

        SelectionPopoverRequest.postTokenBacked(text: text, requestToken: token, on: center)

        #expect(payload?.requestToken == token)
        #expect(payload?.selection.selectedText == text)
        #expect(payload?.selection.startUTF16 == NSNotFound)
        #expect(payload?.selection.endUTF16 == NSNotFound)
    }

    @Test func dismissalOnlyMatchesItsOwnToken() {
        let center = NotificationCenter()
        let token = UUID()
        let current = SelectionPopoverRequestPayload(selection: TextSelectionInfo(
            selectedText: "Current", startUTF16: NSNotFound, endUTF16: NSNotFound), requestToken: token)
        nonisolated(unsafe) var dismissal: Notification?
        let observer = center.addObserver(forName: .readerSelectionPopoverDismissRequested,
            object: nil, queue: nil) { dismissal = $0 }
        defer { center.removeObserver(observer) }

        SelectionPopoverRequest.dismiss(requestToken: UUID(), on: center)
        #expect(!SelectionPopoverRequest.shouldDismiss(dismissal, pending: current))
        SelectionPopoverRequest.dismiss(requestToken: token, on: center)
        #expect(SelectionPopoverRequest.shouldDismiss(dismissal, pending: current))
        #expect(!SelectionPopoverRequest.shouldDismiss(dismissal, pending: nil))
        let tokenless = SelectionPopoverRequestPayload(selection: current.selection, requestToken: nil)
        #expect(!SelectionPopoverRequest.shouldDismiss(dismissal, pending: tokenless))
    }
}
#endif
