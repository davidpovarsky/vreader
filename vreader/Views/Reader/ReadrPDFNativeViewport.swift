#if canImport(UIKit)
import PDFKit

/// Native point and zoom are valid only for the same live document identity.
/// An absent PDFKit destination remains page-level instead of inventing a point.
@MainActor
struct ReadrPDFNativeViewport {
    let documentIdentity: UUID
    let pageIndex: Int
    let point: CGPoint?
    let scaleFactor: CGFloat
    let autoScales: Bool

    static func capture(connection: ReadrPDFViewConnection) -> Self? {
        guard let identity = connection.documentIdentity, let view = connection.pdfView,
              let document = view.document,
              let page = view.currentDestination?.page ?? view.currentPage else { return nil }
        let index = document.index(for: page)
        guard index != NSNotFound, index >= 0, index < document.pageCount,
              view.scaleFactor.isFinite, view.scaleFactor > 0 else { return nil }
        let native = view.currentDestination?.point
        let point = native.flatMap { $0.x.isFinite && $0.y.isFinite ? $0 : nil }
        return Self(documentIdentity: identity, pageIndex: index, point: point,
            scaleFactor: view.scaleFactor, autoScales: view.autoScales)
    }

    @discardableResult
    func restore(connection: ReadrPDFViewConnection) -> Bool {
        guard connection.documentIdentity == documentIdentity,
              let view = connection.pdfView, let document = view.document,
              pageIndex >= 0, pageIndex < document.pageCount,
              let page = document.page(at: pageIndex) else { return false }
        view.autoScales = false
        view.scaleFactor = scaleFactor
        if let point {
            let destination = PDFDestination(page: page, at: point)
            destination.zoom = scaleFactor
            view.go(to: destination)
        } else { view.go(to: page) }
        view.autoScales = autoScales
        return true
    }
}
#endif
