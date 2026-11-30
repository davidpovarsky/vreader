#if canImport(UIKit)
import PDFKit
import UIKit

/// Temporary search feedback is independent of PDFKit's editable selection.
/// A delayed clear owns only its paint, never the user's selection handles.
@MainActor
enum ReadrPDFSearchPaint {
    static func show(_ match: PDFSelection, in view: PDFView) -> PDFSelection? {
        guard let document = view.document, !document.isLocked,
              !match.pages.isEmpty,
              match.pages.allSatisfy({ document.index(for: $0) != NSNotFound }),
              let paint = match.copy() as? PDFSelection else { return nil }
        paint.color = UIColor.systemYellow.withAlphaComponent(0.4)
        view.highlightedSelections = [paint]
        return paint
    }

    static func clear(_ paint: PDFSelection, from view: PDFView) {
        guard let visible = view.highlightedSelections,
              visible.contains(where: { $0 === paint }) else { return }
        view.highlightedSelections = visible.filter { $0 !== paint }
    }
}
#endif
