#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr native page selection source mapping")
@MainActor
struct ReadrNativePageSelectionTests {
    @Test func movingNonemptyHandlesImmediatelyRevokesTheOldMenu() throws {
        let center = NotificationCenter()
        let selection = ReadrNativePageSelection(notificationCenter: center)
        selection.configure(text: "Alpha Bravo", pageRange: NSRange(location: 0, length: 11),
                            map: .identity(sourceLength: 11))
        nonisolated(unsafe) var posted: [SelectionPopoverRequestPayload] = []
        nonisolated(unsafe) var dismissed: [Notification] = []
        let first = center.addObserver(forName: .readerSelectionPopoverRequested, object: nil, queue: nil) {
            if let payload = SelectionPopoverRequest.payload(from: $0) { posted.append(payload) }
        }
        let second = center.addObserver(forName: .readerSelectionPopoverDismissRequested, object: nil, queue: nil) {
            dismissed.append($0)
        }
        defer { center.removeObserver(first); center.removeObserver(second); selection.invalidate() }
        let view = UITextView()
        view.text = "Alpha Bravo"
        view.selectedRange = NSRange(location: 0, length: 5)
        _ = selection.textView(view, editMenuForTextIn: view.selectedRange, suggestedActions: [])
        let previous = try #require(posted.first)
        view.selectedRange = NSRange(location: 6, length: 5)
        selection.textViewDidChangeSelection(view)
        #expect(dismissed.contains { SelectionPopoverRequest.shouldDismiss($0, pending: previous) })
        #expect(posted.count == 1, "The old menu must be revoked before the new debounce finishes")
        _ = selection.textView(view, editMenuForTextIn: view.selectedRange, suggestedActions: [])
        #expect(posted.count == 2)
        #expect(posted.last?.selection.selectedText == "Bravo")
        #expect(posted.last?.requestToken != previous.requestToken)
    }

    @Test func cancelledReadinessLetsTheSameNativeRangePublishAndCopyAgain() throws {
        let center = NotificationCenter()
        let selection = ReadrNativePageSelection(notificationCenter: center)
        let selected = "שָׁלוֹם 👩🏽‍💻 e\u{301}"
        let text = "Prefix \(selected) suffix"
        let source = text as NSString
        let range = source.range(of: selected)
        selection.configure(text: text, pageRange: NSRange(location: 0, length: source.length),
                            map: .identity(sourceLength: source.length))
        nonisolated(unsafe) var posted: [SelectionPopoverRequestPayload] = []
        let observer = center.addObserver(forName: .readerSelectionPopoverRequested, object: nil, queue: nil) {
            if let payload = SelectionPopoverRequest.payload(from: $0) { posted.append(payload) }
        }
        defer { center.removeObserver(observer); selection.invalidate() }
        let view = UITextView()
        view.isSelectable = true
        view.text = text
        view.selectedRange = range

        _ = selection.textView(view, editMenuForTextIn: range, suggestedActions: [])
        let first = try #require(posted.first)
        let token = try #require(first.requestToken)
        _ = selection.textView(view, editMenuForTextIn: range, suggestedActions: [])
        #expect(posted.count == 1)

        SelectionPopoverRequest.readinessWasCancelled(requestToken: token, on: center)
        #expect(view.selectedRange == range)
        #expect(posted.count == 1, "Cancellation alone must not present a new menu")
        _ = selection.textView(view, editMenuForTextIn: view.selectedRange, suggestedActions: [])

        #expect(posted.count == 2)
        let fresh = try #require(posted.last)
        #expect(fresh.requestToken != token)
        #expect(fresh.selection.startUTF16 == range.location)
        #expect(fresh.selection.endUTF16 == NSMaxRange(range))
        var copied: String?
        let result = SelectionPopoverActionRouter.route(action: .copy, payload: fresh,
            notificationCenter: center, copyText: { copied = $0 })
        #expect(result == .completed)
        #expect(copied?.utf8.elementsEqual(selected.utf8) == true)
    }

    @Test func lateReadinessCancellationDoesNotRetireTheSupersedingSelection() throws {
        let center = NotificationCenter()
        let selection = ReadrNativePageSelection(notificationCenter: center)
        selection.configure(text: "Alpha Bravo", pageRange: NSRange(location: 0, length: 11),
                            map: .identity(sourceLength: 11))
        nonisolated(unsafe) var posted: [SelectionPopoverRequestPayload] = []
        let observer = center.addObserver(forName: .readerSelectionPopoverRequested, object: nil, queue: nil) {
            if let payload = SelectionPopoverRequest.payload(from: $0) { posted.append(payload) }
        }
        defer { center.removeObserver(observer); selection.invalidate() }
        let view = UITextView()
        view.isSelectable = true
        view.text = "Alpha Bravo"
        view.selectedRange = NSRange(location: 0, length: 5)
        _ = selection.textView(view, editMenuForTextIn: view.selectedRange, suggestedActions: [])
        let old = try #require(posted.first?.requestToken)

        let newerRange = NSRange(location: 6, length: 5)
        view.selectedRange = newerRange
        selection.textViewDidChangeSelection(view)
        _ = selection.textView(view, editMenuForTextIn: newerRange, suggestedActions: [])
        #expect(posted.count == 2)
        let newer = try #require(posted.last)
        #expect(newer.requestToken != old)
        #expect(newer.selection.selectedText == "Bravo")

        SelectionPopoverRequest.readinessWasCancelled(requestToken: old, on: center)
        #expect(view.selectedRange == newerRange)
        _ = selection.textView(view, editMenuForTextIn: newerRange, suggestedActions: [])
        #expect(posted.count == 2)
        #expect(posted.last == newer)
    }

    @Test func projectionChangeInvalidatesEvenWhenDisplayedTextAndPageStayIdentical() async throws {
        let center = NotificationCenter()
        let selection = ReadrNativePageSelection(notificationCenter: center)
        let range = NSRange(location: 0, length: 5)
        selection.configure(text: "Alpha", pageRange: range, map: .identity(sourceLength: 5))
        nonisolated(unsafe) var payload: SelectionPopoverRequestPayload?
        nonisolated(unsafe) var dismissed: [Notification] = []
        let first = center.addObserver(forName: .readerSelectionPopoverRequested, object: nil, queue: nil) {
            payload = SelectionPopoverRequest.payload(from: $0)
        }
        let second = center.addObserver(forName: .readerSelectionPopoverDismissRequested, object: nil, queue: nil) {
            dismissed.append($0)
        }
        defer { center.removeObserver(first); center.removeObserver(second); selection.invalidate() }
        _ = selection.textView(UITextView(), editMenuForTextIn: range, suggestedActions: [])
        let previous = try #require(payload)
        selection.configure(text: "Alpha", pageRange: range,
            map: BilingualDisplaySegmentMap(sourceLength: 10, segments: [
                .source(sourceRange: 5..<10, displayRange: 0..<5),
            ]))
        // Representable reconfiguration defers SwiftUI-facing delivery by one
        // main-actor turn; token matching must still revoke only this menu.
        await Task.yield()
        #expect(dismissed.contains { SelectionPopoverRequest.shouldDismiss($0, pending: previous) })
        #expect(selection.selectionInfo(for: range)?.startUTF16 == 5)
    }

    @Test func secondPageSelectionRetainsExactUnicodeAndWholeSourceOffsets() throws {
        let text = "First page\nשָׁלוֹם 👩🏽‍💻 e\u{301}\nRemaining text"
        let source = text as NSString
        let page = source.range(of: "שָׁלוֹם 👩🏽‍💻 e\u{301}")
        let selection = ReadrNativePageSelection()
        selection.configure(text: text, pageRange: page, map: .identity(sourceLength: source.length))
        let info = try #require(selection.selectionInfo(for: NSRange(location: 0, length: page.length)))
        #expect(info.selectedText == source.substring(with: page))
        #expect(info.startUTF16 == page.location)
        #expect(info.endUTF16 == NSMaxRange(page))
        #expect(selection.selectionInfo(for: NSRange(location: page.length, length: 1)) == nil)
    }

    @Test func bilingualPageOffsetIsComposedBeforeSourceProjection() throws {
        let text = "FirstTRANSLATEDLast"
        let map = BilingualDisplaySegmentMap(sourceLength: 9, segments: [
            .source(sourceRange: 0..<5, displayRange: 0..<5),
            .synthetic(displayRange: 5..<15),
            .source(sourceRange: 5..<9, displayRange: 15..<19),
        ])
        let selection = ReadrNativePageSelection()
        selection.configure(text: text, pageRange: NSRange(location: 15, length: 4), map: map)
        let info = try #require(selection.selectionInfo(for: NSRange(location: 0, length: 4)))
        #expect(info.selectedText == "Last")
        #expect(info.startUTF16 == 5)
        #expect(info.endUTF16 == 9)
    }

    @Test func highlightCrossingSpineIsClippedToEachRealPage() {
        let highlight = NSRange(location: 18, length: 8)
        #expect(NativeTextPagedView.localIntersection(highlight, page: NSRange(location: 0, length: 20))
            == NSRange(location: 18, length: 2))
        #expect(NativeTextPagedView.localIntersection(highlight, page: NSRange(location: 20, length: 20))
            == NSRange(location: 0, length: 6))
        #expect(NativeTextPagedView.localIntersection(highlight, page: NSRange(location: 40, length: 20)) == nil)
    }

    @Test func rendererAndPaginatorShareActualTwoColumnGeometry() {
        let container = NativePagedContainer(frame: CGRect(x: 0, y: 0, width: 900, height: 500))
        container.columns = 2
        container.isRTL = true
        let config = TXTViewConfig()
        container.applyConfig(config)
        container.layoutIfNeeded()
        let textWidth = container.textView.bounds.width - container.textView.textContainerInset.left
            - container.textView.textContainerInset.right
        #expect(textWidth == ReadrPageSpread.textWidth(available: 900, columns: 2, fontSize: config.fontSize))
        #expect(container.textView.frame.minX > container.secondTextView.frame.minX)
        #expect(container.spine.frame.width == 1)
        #expect(container.textView.textContainer.lineFragmentPadding == 0)
        #expect(container.secondTextView.textContainer.lineFragmentPadding == 0)
    }
}
#endif
