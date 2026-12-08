#if canImport(UIKit)
import PDFKit
import UIKit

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


/// Keep the existing PDFKit surface and its page-space point while SwiftUI
/// resizes it or reconnects the native thumbnail strip. Geometry transactions
/// are synchronous: no saved position is replayed on a later run-loop turn.
@MainActor
final class ReadrPDFViewportView: PDFView {
    weak var viewportConnection: ReadrPDFViewConnection?
    private var geometryDepth = 0
    private var geometryViewport: ReadrPDFNativeViewport?
    private var isPreservingViewport = false
    private var isViewportPreservationActive = true

    override var frame: CGRect {
        willSet { beginGeometryChange(from: frame.size, to: newValue.size) }
        didSet { finishGeometryChange() }
    }

    override var bounds: CGRect {
        willSet { beginGeometryChange(from: bounds.size, to: newValue.size) }
        didSet { finishGeometryChange() }
    }

    /// Only native strip attachment/detachment uses this nonescaping scope.
    /// A later search, page turn, scroll or pinch cannot encounter a queued
    /// restore from it.
    func preservingManualViewport(during change: () -> Void) {
        guard !isPreservingViewport, geometryDepth == 0 else { change(); return }
        let viewport = captureManualViewport()
        isPreservingViewport = true
        change()
        isPreservingViewport = false
        settle(viewport)
    }

    func invalidateViewportPreservation() {
        isViewportPreservationActive = false
        geometryViewport = nil
        viewportConnection = nil
    }

    private func beginGeometryChange(from old: CGSize, to new: CGSize) {
        guard !isPreservingViewport else { return }
        let isOuterChange = geometryDepth == 0
        geometryDepth += 1
        guard isOuterChange else { return }
        geometryViewport = nil
        if old != new,
           old.width > 0, old.height > 0,
           new.width.isFinite, new.height.isFinite,
           new.width > 0, new.height > 0 {
            geometryViewport = captureManualViewport()
        }
    }

    private func finishGeometryChange() {
        guard !isPreservingViewport, geometryDepth > 0 else { return }
        geometryDepth -= 1
        guard geometryDepth == 0 else { return }
        let viewport = geometryViewport
        geometryViewport = nil
        settle(viewport)
    }

    private func captureManualViewport() -> ReadrPDFNativeViewport? {
        guard isViewportPreservationActive, !isPreservingViewport,
              window != nil, !accessibilityElementsHidden, !autoScales,
              !Self.hasActiveInteraction(in: self),
              let connection = viewportConnection, connection.pdfView === self else { return nil }
        // PDFKit may request layout from a destination getter. Do not capture
        // another geometry transaction while sampling the same native view.
        isPreservingViewport = true
        defer { isPreservingViewport = false }
        guard let viewport = ReadrPDFNativeViewport.capture(connection: connection),
              viewport.point != nil else { return nil }
        return viewport
    }

    private func settle(_ viewport: ReadrPDFNativeViewport?) {
        guard let viewport, isViewportPreservationActive, !isPreservingViewport,
              window != nil, !accessibilityElementsHidden, !autoScales,
              !Self.hasActiveInteraction(in: self),
              let connection = viewportConnection, connection.pdfView === self,
              connection.documentIdentity == viewport.documentIdentity else { return }
        isPreservingViewport = true
        defer { isPreservingViewport = false }
        layoutIfNeeded()
        guard isViewportPreservationActive, window != nil,
              !accessibilityElementsHidden, !autoScales, connection.pdfView === self,
              connection.documentIdentity == viewport.documentIdentity,
              !Self.hasActiveInteraction(in: self) else { return }
        if let current = ReadrPDFNativeViewport.capture(connection: connection),
           current.pageIndex == viewport.pageIndex,
           current.autoScales == viewport.autoScales,
           abs(current.scaleFactor - viewport.scaleFactor) < 0.0001,
           let before = viewport.point, let after = current.point,
           abs(before.x - after.x) < 0.0001,
           abs(before.y - after.y) < 0.0001 {
            return
        }
        _ = viewport.restore(connection: connection)
        layoutIfNeeded()
    }

    private static func hasActiveInteraction(in view: UIView) -> Bool {
        if let scroll = view as? UIScrollView,
           scroll.isTracking || scroll.isDragging || scroll.isDecelerating { return true }
        if view.gestureRecognizers?.contains(where: {
            ($0 is UIPanGestureRecognizer || $0 is UIPinchGestureRecognizer)
                && ($0.state == .began || $0.state == .changed)
        }) == true { return true }
        return view.subviews.contains { hasActiveInteraction(in: $0) }
    }
}

#endif
