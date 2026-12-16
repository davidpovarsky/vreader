// Non-text engines carry their real native anchor in a token cache. Their
// shared menu payload must never pretend to have book-global UTF-16 offsets.
#if canImport(UIKit)
import Foundation

extension Notification.Name {
    static let readerSelectionPopoverDismissRequested = Notification.Name(
        "vreader.readerSelectionPopoverDismissRequested")
    static let readerSelectionReadinessCancelled = Notification.Name(
        "vreader.readerSelectionReadinessCancelled")
}

extension SelectionPopoverRequest {
    /// A PDF/CFI-backed selection. Only text actions consume this payload;
    /// highlight and note consumers must resolve the mandatory token to the
    /// native geometry/CFI captured by their own engine.
    static func postTokenBacked(
        text: String, requestToken: UUID, on notificationCenter: NotificationCenter = .default,
        readerToken: UUID? = nil
    ) {
        post(payload: .tokenBacked(text: text, requestToken: requestToken, readerToken: readerToken),
             on: notificationCenter)
    }

    /// Native selection invalidation only closes that selection's card. A
    /// delayed clear from selection A cannot dismiss a newer selection B.
    static func dismiss(requestToken: UUID, on notificationCenter: NotificationCenter = .default) {
        notificationCenter.post(name: .readerSelectionPopoverDismissRequested, object: requestToken)
    }

    /// A cancelled setup ends one menu request while leaving the native text selected.
    static func readinessWasCancelled(
        requestToken: UUID, on notificationCenter: NotificationCenter = .default
    ) {
        notificationCenter.post(name: .readerSelectionReadinessCancelled, object: requestToken)
    }

    nonisolated static func shouldDismiss(
        _ notification: Notification?, pending: SelectionPopoverRequestPayload?
    ) -> Bool {
        guard let token = notification?.object as? UUID else { return false }
        return pending?.requestToken == token
    }
}
extension SelectionPopoverRequestPayload {
    static func tokenBacked(
        text: String, requestToken: UUID, readerToken: UUID?,
        allowsSourceAnchoredActions: Bool = true
    ) -> Self {
        Self(selection: TextSelectionInfo(selectedText: text, startUTF16: NSNotFound, endUTF16: NSNotFound),
             requestToken: requestToken, readerToken: readerToken,
             allowsSourceAnchoredActions: allowsSourceAnchoredActions)
    }
}
#endif
