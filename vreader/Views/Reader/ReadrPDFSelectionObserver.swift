// Readr's 350ms settled-selection policy, adapted to the existing PDF bridge.
// All rendering, handles and source selection remain owned by PDFKit.
// See docs/readr-ui/READR_NOTICE.md for Readr's MIT attribution.
#if canImport(UIKit)
import OSLog
import PDFKit
import UIKit

@MainActor
final class ReadrPDFSelectionObserver {
    static let log = Logger(subsystem: "com.vreader.app", category: "PDFSelection")
    private let delay: Duration
    private let onSettled: (ReadrPDFSelectionSnapshot?) -> Void
    private var task: Task<Void, Never>?
    private var generation: UInt64 = 0

    init(delay: Duration = .milliseconds(350),
         onSettled: @escaping (ReadrPDFSelectionSnapshot?) -> Void) {
        self.delay = delay
        self.onSettled = onSettled
    }

    func selectionDidChange(in view: PDFView, mapped: ReadrPDFSelectionSnapshot? = nil) {
        // Invalidate the prior token as soon as a handle moves. A pending menu
        // action must not operate on yesterday's range during a fresh drag.
        invalidate()
        guard let document = view.document, !document.isLocked,
              let selection = view.currentSelection,
              !(selection.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let expectedGeneration = generation
        let delay = delay
        let captured = mapped == nil ? nil : Self.nativeSelection(in: view)
        task = Task { [weak self, weak view, weak document] in
            do { try await Task.sleep(for: delay) }
            catch { return }
            guard !Task.isCancelled, let self, let view, let document,
                  generation == expectedGeneration, view.document === document,
                  let selection = view.currentSelection else { return }
            let current = mapped == nil ? nil : Self.nativeSelection(in: view)
            let kept = mapped?.belongs(to: document) == true
                && ReadrPDFInteractionState.keepsMapping(captured: captured, current: current) ? mapped : nil
            if mapped != nil, kept == nil {
                Self.log.notice("Corrected selection no longer matches the native range; using PDFKit's text")
            }
            guard let snapshot = kept ?? ReadrPDFSelectionSnapshot.capture(selection: selection, in: view),
                  snapshot.belongs(to: document) else { return }
            task = nil
            Self.dismissSystemEditMenus(in: view)
            onSettled(snapshot)
        }
    }

    /// The exact page and visible characters selected now. Nil across pages.
    static func nativeSelection(in view: PDFView) -> ReadrPDFInteractionState.NativeSelection? {
        guard let selection = view.currentSelection, let document = view.document else { return nil }
        return nativeSelection(selection, in: document)
    }

    static func nativeSelection(_ selection: PDFSelection,
                                in document: PDFDocument) -> ReadrPDFInteractionState.NativeSelection? {
        guard selection.pages.count == 1, let page = selection.pages.first, page.document === document else { return nil }
        let ranges = (0..<selection.numberOfTextRanges(on: page)).map { selection.range(at: $0, on: page) }
        return .init(page: document.index(for: page), ranges: ranges, in: page.string ?? "")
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
