// Optional PDF source adapter. Other text readers retain their existing post.
#if canImport(UIKit)
import UIKit

extension TXTTextViewBridge.Coordinator {
    func updateSelectionPolicy(allowsTextSelection: Bool,
                               onSelectionRequest: ((TextSelectionInfo, UUID) -> Void)?, in view: UITextView) {
        self.allowsTextSelection = allowsTextSelection
        self.onSelectionRequest = onSelectionRequest
        if !allowsTextSelection {
            selectionCardFallback.cancel()
            invalidateAdaptedSelection(deferred: true)
            let highlightView = view as? HighlightableTextView
            let replacing = highlightView?.isReplacingText ?? false
            highlightView?.isReplacingText = true
            view.selectedRange = NSRange(location: 0, length: 0)
            highlightView?.isReplacingText = replacing
        }
        view.isSelectable = allowsTextSelection
    }

    func invalidateAdaptedSelection(deferred: Bool = false) {
        guard let token = adaptedSelectionToken else { return }
        adaptedSelectionToken = nil
        adaptedSelectionRange = nil
        if deferred {
            Task { @MainActor in SelectionPopoverRequest.dismiss(requestToken: token) }
        } else { SelectionPopoverRequest.dismiss(requestToken: token) }
    }

    func postSelectionRequest(from view: UITextView, range: NSRange) {
        guard allowsTextSelection, view.isSelectable else { return }
        if let onSelectionRequest {
            guard let info = TXTBridgeShared.selectionInfo(text: view.text ?? "", range: range,
                bilingualSegmentMap: bilingualSegmentMap, documentBaseOffsetUTF16: documentBaseOffsetUTF16) else { return }
            invalidateAdaptedSelection()
            let token = UUID()
            adaptedSelectionToken = token
            adaptedSelectionRange = range
            onSelectionRequest(info, token)
        } else {
            TXTBridgeShared.postSelectionNotification(.readerSelectionPopoverRequested,
                from: view, range: range, bilingualSegmentMap: bilingualSegmentMap,
                documentBaseOffsetUTF16: documentBaseOffsetUTF16, readerToken: readerToken)
        }
    }
}
#endif
