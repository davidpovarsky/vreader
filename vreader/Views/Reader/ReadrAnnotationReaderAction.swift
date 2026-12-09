// Readr edit-menu handoff into VReader's existing text-only Ask/Listen paths.
// No format locator is invented: non-text anchors carry unavailable UTF16
// offsets and preserve the original highlight identity/anchor as metadata.
import Foundation

struct ReadrAnnotationReaderAction: Equatable, Sendable {
    let notificationName: Notification.Name
    let highlightID: UUID
    let selection: TextSelectionInfo
    let anchor: AnnotationAnchor?
    let readerToken: UUID?

    init?(action: HighlightPopoverAction, content: HighlightPopoverContent, readerToken: UUID? = nil) {
        switch action {
        case .askAI: notificationName = .readerAskAIRequested
        case .read: notificationName = .readerReadAloudRequested
        case .readFromHere:
            guard content.bookFormat == .pdf else { return nil }
            notificationName = .readerPDFListenFromHereRequested
        default: return nil
        }
        guard !content.highlightedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        highlightID = content.id
        anchor = content.anchor
        self.readerToken = readerToken
        let offsets: (Int, Int)
        if action != .readFromHere, let anchor = content.anchor, case let .text(_, start, end) = anchor {
            offsets = (start, end)
        } else {
            offsets = (NSNotFound, NSNotFound)
        }
        selection = TextSelectionInfo(selectedText: content.highlightedText,
            startUTF16: offsets.0, endUTF16: offsets.1).capturingDocumentOrigin(baseOffsetUTF16: 0)
    }

    /// Called only from the real popover/sheet dismissal completion.
    @MainActor
    func post(on center: NotificationCenter = .default, readerToken: UUID? = nil) {
        var info: [AnyHashable: Any] = ["highlightID": highlightID]
        if let anchor { info["highlightAnchor"] = anchor }
        center.post(name: notificationName, object: selection,
            userInfo: ReadrReaderEventTarget.userInfo(readerToken: self.readerToken ?? readerToken, merging: info))
    }
}
