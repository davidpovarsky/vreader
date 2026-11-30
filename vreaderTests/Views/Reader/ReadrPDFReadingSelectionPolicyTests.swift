#if canImport(UIKit)
import UIKit
import Testing
@testable import vreader

@Suite("Readr PDF text surfaces enforce copy permission without disabling navigation")
@MainActor
struct ReadrPDFReadingSelectionPolicyTests {
    @Test func scrollingAdapterGetsExactSourceAndPermissionRevocationClearsNativeHandles() throws {
        let view = HighlightableTextView()
        view.text = "first needle second"
        view.isScrollEnabled = true
        let coordinator = TXTTextViewBridge.Coordinator(delegate: nil)
        coordinator.activeTextView = view
        coordinator.bilingualSegmentMap = .identity(sourceLength: (view.text as NSString).length)
        var captured: [(TextSelectionInfo, UUID)] = []
        coordinator.updateSelectionPolicy(allowsTextSelection: true,
            onSelectionRequest: { captured.append(($0, $1)) }, in: view)
        let range = (view.text as NSString).range(of: "needle")
        view.selectedRange = range
        _ = coordinator.textView(view, editMenuForTextIn: range, suggestedActions: [])
        #expect(captured.count == 1)
        #expect(captured[0].0.selectedText == "needle")
        #expect(captured[0].0.startUTF16 == range.location)
        #expect(captured[0].0.documentStartUTF16 == nil)

        coordinator.updateSelectionPolicy(allowsTextSelection: false,
            onSelectionRequest: { captured.append(($0, $1)) }, in: view)
        #expect(!view.isSelectable)
        #expect(view.selectedRange.length == 0)
        #expect(view.isScrollEnabled && view.isUserInteractionEnabled)
        _ = coordinator.textView(view, editMenuForTextIn: range, suggestedActions: [])
        #expect(captured.count == 1)
    }

    @Test func nativePageAdapterKeepsProducerTokenAndPageOffsetWithNoDefaultDuplicatePost() throws {
        let center = NotificationCenter()
        let selection = ReadrNativePageSelection(notificationCenter: center)
        let source = "prefix selected suffix"
        var captures: [(TextSelectionInfo, UUID)] = []
        selection.configure(text: source, pageRange: NSRange(location: 7, length: 15),
            map: .identity(sourceLength: (source as NSString).length),
            readerToken: UUID(), allowsTextSelection: true,
            onSelectionRequest: { captures.append(($0, $1)) })
        let view = HighlightableTextView()
        view.text = "selected suffix"
        let range = NSRange(location: 0, length: 8)
        view.selectedRange = range
        _ = selection.textView(view, editMenuForTextIn: range, suggestedActions: [])
        _ = selection.textView(view, editMenuForTextIn: range, suggestedActions: [])
        #expect(captures.count == 1)
        #expect(captures[0].0.startUTF16 == 7)
        #expect(captures[0].0.endUTF16 == 15)
        #expect(captures[0].0.selectedText == "selected")
        #expect(captures[0].0.documentStartUTF16 == nil)

        selection.configure(text: source, pageRange: NSRange(location: 7, length: 15),
            map: .identity(sourceLength: (source as NSString).length), allowsTextSelection: false,
            onSelectionRequest: { captures.append(($0, $1)) })
        NativeTextPagedView.applySelectionPolicy(false, to: view, selection: selection)
        #expect(!view.isSelectable)
        #expect(view.selectedRange.length == 0)
        #expect(view.isUserInteractionEnabled)
        _ = selection.textView(view, editMenuForTextIn: range, suggestedActions: [])
        #expect(captures.count == 1)
    }

    @Test func disabledNativeSelectionStillLeavesBothPageTurnKeyCommandsAvailable() {
        let container = NativePagedContainer()
        container.pagedLayout = .paged
        for view in [container.textView, container.secondTextView] {
            view.text = "A page"
            view.selectedRange = NSRange(location: 0, length: 1)
            NativeTextPagedView.applySelectionPolicy(false, to: view, selection: ReadrNativePageSelection())
        }
        #expect(container.keyCommands?.count == 2)
        #expect(container.isUserInteractionEnabled)
        #expect(container.textView.isUserInteractionEnabled)
        #expect(container.secondTextView.isUserInteractionEnabled)
    }
}
#endif
