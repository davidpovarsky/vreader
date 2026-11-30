// Readr's 350ms settled-selection policy, adapted to the existing PDF bridge.
// All rendering, handles and source selection remain owned by PDFKit.
// See docs/readr-ui/READR_NOTICE.md for Readr's MIT attribution.
#if canImport(UIKit)
import PDFKit
import UIKit

@MainActor
final class ReadrPDFSelectionObserver {
    private let delay: Duration
    private let onSettled: (ReadrPDFSelectionSnapshot?) -> Void
    private var task: Task<Void, Never>?
    private var generation: UInt64 = 0

    init(delay: Duration = .milliseconds(350),
         onSettled: @escaping (ReadrPDFSelectionSnapshot?) -> Void) {
        self.delay = delay
        self.onSettled = onSettled
    }

    func selectionDidChange(in view: PDFView) {
        // Invalidate the prior token as soon as a handle moves. A pending menu
        // action must not operate on yesterday's range during a fresh drag.
        invalidate()
        guard let document = view.document, !document.isLocked,
              let selection = view.currentSelection,
              !(selection.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let expectedGeneration = generation
        let delay = delay
        task = Task { [weak self, weak view, weak document] in
            do { try await Task.sleep(for: delay) }
            catch { return }
            guard !Task.isCancelled, let self, let view, let document,
                  generation == expectedGeneration, view.document === document,
                  let selection = view.currentSelection,
                  let snapshot = ReadrPDFSelectionSnapshot.capture(selection: selection, in: view) else { return }
            task = nil
            Self.dismissSystemEditMenus(in: view)
            onSettled(snapshot)
        }
    }

    func invalidate(notify: Bool = true) {
        generation &+= 1
        task?.cancel()
        task = nil
        if notify { onSettled(nil) }
    }

    /// UIKit exposes edit-menu interactions and dismissal publicly. Walking
    /// UIView's public hierarchy does not depend on any PDFKit class names,
    /// replace its delegates, clear its selection, or remove selection handles.
    private static func dismissSystemEditMenus(in view: UIView) {
        for interaction in view.interactions {
            (interaction as? UIEditMenuInteraction)?.dismissMenu()
            (interaction as? UIContextMenuInteraction)?.dismissMenu()
        }
        for child in view.subviews { dismissSystemEditMenus(in: child) }
    }

    deinit { task?.cancel() }
}
#endif
