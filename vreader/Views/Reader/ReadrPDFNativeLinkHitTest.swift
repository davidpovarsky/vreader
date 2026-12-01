#if canImport(UIKit)
import Foundation
import PDFKit

/// Public PDFKit geometry decides whether PDFKit owns this link touch. This
/// helper reads the native annotation only; it never follows or replays a link.
@MainActor
enum ReadrPDFNativeLinkHitTest {
    static func containsLink(at location: CGPoint, in view: PDFView) -> Bool {
        guard location.x.isFinite, location.y.isFinite, view.bounds.contains(location),
              let document = view.document, !document.isLocked,
              let page = view.page(for: location, nearest: false),
              page.document === document else { return false }
        let point = view.convert(location, to: page)
        guard point.x.isFinite, point.y.isFinite else { return false }
        return page.annotations.contains { annotation in
            let bounds = annotation.bounds
            // PDFAnnotation.type returns "Link"; the subtype constant is "/Link".
            return annotation.shouldDisplay && annotation.type == "Link"
                && (annotation.action != nil || annotation.destination != nil || annotation.url != nil)
                && bounds.origin.x.isFinite && bounds.origin.y.isFinite
                && bounds.size.width.isFinite && bounds.size.height.isFinite
                && bounds.size.width > 0 && bounds.size.height > 0 && bounds.contains(point)
        }
    }
}
#endif
