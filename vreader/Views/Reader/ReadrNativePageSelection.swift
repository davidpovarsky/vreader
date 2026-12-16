// Real UITextView selection for a TextKit page. The displayed slice is mapped
// back to the existing source domain before posting the shared action payload.
#if canImport(UIKit)
import Combine
import UIKit

@MainActor
final class ReadrNativePageSelection: NSObject, UITextViewDelegate {
    private let fallback = SelectionCardFallback()
    private let notificationCenter: NotificationCenter
    private var readinessCancellation: AnyCancellable?
    private var requestToken: UUID?
    private var postedRange: NSRange?
    private var fullText = ""
    private var pageRange = NSRange(location: 0, length: 0)
    private var map = BilingualDisplaySegmentMap.identity(sourceLength: 0)
    private(set) var documentBaseOffsetUTF16: Int?
    private(set) var readerToken: UUID?
    private var allowsTextSelection = true
    private var onSelectionRequest: ((TextSelectionInfo, UUID) -> Void)?

    init(notificationCenter: NotificationCenter = .default) {
        self.notificationCenter = notificationCenter
        super.init()
        readinessCancellation = notificationCenter.publisher(for: .readerSelectionReadinessCancelled)
            .sink { [weak self] notification in
                guard let token = notification.object as? UUID else { return }
                MainActor.assumeIsolated {
                    guard let self, self.requestToken == token else { return }
                    // Keep UITextView.selectedRange. The next native request for
                    // those same characters must be eligible for a fresh card.
                    self.resetPostedRequest()
                }
            }
    }

    func configure(text: String, pageRange: NSRange, map: BilingualDisplaySegmentMap,
                   documentBaseOffsetUTF16: Int? = nil, readerToken: UUID? = nil,
                   allowsTextSelection: Bool = true,
                   onSelectionRequest: ((TextSelectionInfo, UUID) -> Void)? = nil) {
        // A resize may replace the glyph slice, but must not dismiss another
        // column's newer selection. The token-scoped dismiss handles that.
        if self.pageRange != pageRange || fullText != text || self.map != map
            || self.documentBaseOffsetUTF16 != documentBaseOffsetUTF16 || self.readerToken != readerToken
            || self.allowsTextSelection != allowsTextSelection {
            invalidate(deferPresentationDismissal: true)
        }
        self.fullText = text
        self.pageRange = pageRange
        self.map = map
        self.documentBaseOffsetUTF16 = documentBaseOffsetUTF16
        self.readerToken = readerToken
        self.allowsTextSelection = allowsTextSelection
        self.onSelectionRequest = onSelectionRequest
    }

    func invalidate(deferPresentationDismissal: Bool = false) {
        let requestToken = self.requestToken
        resetPostedRequest()
        if let requestToken {
            if deferPresentationDismissal {
                // updateUIView must not mutate its enclosing SwiftUI state.
                // The old token cannot dismiss a newer column's selection.
                let center = notificationCenter
                Task { @MainActor in SelectionPopoverRequest.dismiss(requestToken: requestToken, on: center) }
            } else {
                SelectionPopoverRequest.dismiss(requestToken: requestToken, on: notificationCenter)
            }
        }
    }

    private func resetPostedRequest() {
        fallback.cancel()
        requestToken = nil
        postedRange = nil
    }

    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                  suggestedActions: [UIMenuElement]) -> UIMenu? {
        if allowsTextSelection, textView.isSelectable, range.length > 0, fallback.shouldMenuPathPost(range: range) {
            if postedRange != range { invalidate() }
            fallback.recordMenuPathPost(range: range)
            post(range: range)
        }
        return UIMenu(children: [])
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        guard allowsTextSelection, textView.isSelectable,
              (textView as? HighlightableTextView)?.isReplacingText != true else { return }
        let range = textView.selectedRange
        if range.length == 0 { invalidate(); return }
        // A live nonempty A→B handle change revokes A immediately. Retain
        // same-range fast-path dedup when UIKit repeats its callback.
        if let postedRange, postedRange != range { invalidate() }
        fallback.selectionChanged(range: range) { [weak self, weak textView] armed in
            guard let self, let textView, textView.selectedRange == armed else { return }
            self.post(range: armed)
        }
    }

    /// Testable mapping uses the same real selection path as the delegate.
    func selectionInfo(for range: NSRange) -> TextSelectionInfo? {
        guard allowsTextSelection, range.location != NSNotFound, range.location >= 0, range.length > 0,
              range.location <= pageRange.length,
              range.length <= pageRange.length - range.location else { return nil }
        let wholeRange = NSRange(location: pageRange.location + range.location, length: range.length)
        return TXTBridgeShared.selectionInfo(text: fullText, range: wholeRange, bilingualSegmentMap: map,
            documentBaseOffsetUTF16: documentBaseOffsetUTF16)
    }

    private func post(range: NSRange) {
        guard let info = selectionInfo(for: range) else { return }
        let token = UUID()
        requestToken = token
        postedRange = range
        if let onSelectionRequest { onSelectionRequest(info, token) }
        else {
            SelectionPopoverRequest.post(selection: info, on: notificationCenter, requestToken: token,
                readerToken: readerToken)
        }
    }
}
#endif
