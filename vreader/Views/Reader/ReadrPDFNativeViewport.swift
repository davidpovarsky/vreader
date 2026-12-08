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


/// Keep the existing PDFKit surface and a measured page-to-view anchor while
/// SwiftUI changes its geometry. PDFDestination navigation has no view-space
/// anchor contract, so geometry restoration uses the document's native scroll
/// view and public coordinate conversions. No position is queued for later.
@MainActor
final class ReadrPDFViewportView: PDFView {
    /// Values only: this short-lived snapshot retains no PDFKit/UIKit object.
    private struct ManualViewport {
        let documentIdentity: UUID
        let pageIndex: Int
        let pointInPage: CGPoint
        let pointInView: CGPoint
        let boundsOrigin: CGPoint
        let scaleFactor: CGFloat
    }

    weak var viewportConnection: ReadrPDFViewConnection?
    weak var attachedThumbnailView: PDFThumbnailView?
    private var geometryDepth = 0
    private var geometryViewport: ManualViewport?
    private var isPreservingViewport = false
    private var isViewportPreservationActive = true
#if DEBUG
    private let viewportDiagnostic = ReadrPDFViewportDiagnostic.makeIfEnabled()
    var viewportDiagnosticSnapshot: ReadrPDFViewportDiagnosticSnapshot? { viewportDiagnostic?.snapshot }

    func recordViewportDiagnostic(_ event: String, measurements: [String: Double] = [:]) {
        viewportDiagnostic?.record(event, view: self, measurements: measurements)
    }

    override func layoutSubviews() {
        recordViewportDiagnostic("pdf.layout.enter")
        super.layoutSubviews()
        recordViewportDiagnostic("pdf.layout.exit")
    }
#endif

    override var frame: CGRect {
        willSet { beginGeometryChange(from: frame.size, to: newValue.size) }
        didSet { finishGeometryChange() }
    }

    override var bounds: CGRect {
        willSet { beginGeometryChange(from: bounds.size, to: newValue.size) }
        didSet { finishGeometryChange() }
    }

    /// Native strip connection/window changes use this nonescaping scope.
    /// A later search, page turn, scroll or pinch cannot encounter a queued
    /// restore from it.
    func preservingManualViewport(during change: () -> Void) {
        guard !isPreservingViewport, geometryDepth == 0 else { change(); return }
        let viewport = captureManualViewport()
#if DEBUG
        recordViewportDiagnostic("attachment.scope.before-change",
                                 measurements: ["hasSnapshot": viewport == nil ? 0 : 1])
#endif
        isPreservingViewport = true
        change()
#if DEBUG
        recordViewportDiagnostic("attachment.scope.after-change")
#endif
        isPreservingViewport = false
        settle(viewport)
#if DEBUG
        recordViewportDiagnostic("attachment.scope.after-settle")
#endif
    }

    func invalidateViewportPreservation() {
        isViewportPreservationActive = false
#if DEBUG
        viewportDiagnostic?.invalidateNativeOffsetObservation()
#endif
        geometryViewport = nil
        attachedThumbnailView = nil
        viewportConnection = nil
    }

    private func beginGeometryChange(from old: CGSize, to new: CGSize) {
#if DEBUG
        recordViewportDiagnostic("geometry.begin", measurements: [
            "depth": Double(geometryDepth), "preserving": isPreservingViewport ? 1 : 0,
            "old.width": Double(old.width), "old.height": Double(old.height),
            "new.width": Double(new.width), "new.height": Double(new.height)])
#endif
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
#if DEBUG
        recordViewportDiagnostic("geometry.finish",
                                 measurements: ["depth": Double(geometryDepth),
                                                "preserving": isPreservingViewport ? 1 : 0])
#endif
        guard !isPreservingViewport, geometryDepth > 0 else { return }
        geometryDepth -= 1
        guard geometryDepth == 0 else { return }
        let viewport = geometryViewport
        geometryViewport = nil
        settle(viewport)
    }

    private func captureManualViewport() -> ManualViewport? {
        guard isViewportPreservationActive, !isPreservingViewport,
              window != nil, !accessibilityElementsHidden, !autoScales,
              !Self.hasActiveInteraction(in: self),
              let connection = viewportConnection, connection.pdfView === self else { return nil }
        // PDFKit coordinate getters can lay out their native views. Keep
        // nested geometry callbacks out of this one synchronous transaction.
        isPreservingViewport = true
        defer { isPreservingViewport = false }
        guard let identity = connection.documentIdentity, let document,
              let page = currentPage, scaleFactor.isFinite, scaleFactor > 0,
              bounds.width > 0, bounds.height > 0 else { return nil }
        let index = document.index(for: page)
        guard index != NSNotFound, index >= 0, index < document.pageCount else { return nil }
        let pointInView = bounds.origin
        let pointInPage = convert(pointInView, to: page)
        guard pointInView.x.isFinite, pointInView.y.isFinite,
              pointInPage.x.isFinite, pointInPage.y.isFinite else { return nil }
#if DEBUG
        recordViewportDiagnostic("capture.manual", measurements: [
            "pageIndex": Double(index), "page.x": Double(pointInPage.x),
            "page.y": Double(pointInPage.y), "view.x": Double(pointInView.x),
            "view.y": Double(pointInView.y)])
#endif
        return ManualViewport(documentIdentity: identity, pageIndex: index,
            pointInPage: pointInPage, pointInView: pointInView,
            boundsOrigin: pointInView, scaleFactor: scaleFactor)
    }

    private func settle(_ viewport: ManualViewport?) {
        guard let viewport, isViewportPreservationActive, !isPreservingViewport,
              window != nil, !accessibilityElementsHidden, !autoScales,
              !Self.hasActiveInteraction(in: self),
              let connection = viewportConnection, connection.pdfView === self,
              connection.documentIdentity == viewport.documentIdentity,
              let document, viewport.pageIndex >= 0, viewport.pageIndex < document.pageCount,
              let page = document.page(at: viewport.pageIndex) else { return }
        isPreservingViewport = true
        defer { isPreservingViewport = false }
        if !scaleFactor.isFinite || abs(scaleFactor - viewport.scaleFactor) >= 0.0001 {
            scaleFactor = viewport.scaleFactor
        }
        layoutIfNeeded()
        // The known native thumbnail can navigate while laying out its subtree.
        // Drain pending work inside this same structural anchor, before measuring.
        if let attachedWindow = window,
           let strip = attachedThumbnailView, strip.pdfView === self,
           strip.window === attachedWindow {
            strip.layoutIfNeeded()
        }
        guard isViewportPreservationActive, window != nil,
              !accessibilityElementsHidden, !autoScales, connection.pdfView === self,
              connection.documentIdentity == viewport.documentIdentity,
              !Self.hasActiveInteraction(in: self),
              let scroll = documentScrollView() else { return }

        let actual = convert(viewport.pointInPage, from: page)
        let desired = CGPoint(
            x: viewport.pointInView.x + bounds.minX - viewport.boundsOrigin.x,
            y: viewport.pointInView.y + bounds.minY - viewport.boundsOrigin.y)
        // UIScrollView's offset is in its own coordinate space, which may
        // differ from PDFView's. Subtract converted points, not raw page units.
        let actualInScroll = convert(actual, to: scroll)
        let desiredInScroll = convert(desired, to: scroll)
        let delta = CGPoint(x: actualInScroll.x - desiredInScroll.x,
                            y: actualInScroll.y - desiredInScroll.y)
        let inset = scroll.adjustedContentInset
        guard scroll.contentSize.width.isFinite, scroll.contentSize.height.isFinite,
              scroll.bounds.width.isFinite, scroll.bounds.height.isFinite,
              scroll.bounds.width > 0, scroll.bounds.height > 0,
              inset.left.isFinite, inset.right.isFinite,
              inset.top.isFinite, inset.bottom.isFinite else { return }
        let minimum = CGPoint(x: -inset.left, y: -inset.top)
        let maximum = CGPoint(
            x: max(minimum.x, scroll.contentSize.width - scroll.bounds.width + inset.right),
            y: max(minimum.y, scroll.contentSize.height - scroll.bounds.height + inset.bottom))
        guard delta.x.isFinite, delta.y.isFinite,
              minimum.x.isFinite, minimum.y.isFinite,
              maximum.x.isFinite, maximum.y.isFinite,
              scroll.contentOffset.x.isFinite, scroll.contentOffset.y.isFinite else { return }
        // When content fits on an axis, PDFKit owns its centering/alignment.
        // Preserve that axis instead of forcing it to the leading inset.
        let offset = CGPoint(
            x: maximum.x > minimum.x
                ? min(maximum.x, max(minimum.x, scroll.contentOffset.x + delta.x))
                : scroll.contentOffset.x,
            y: maximum.y > minimum.y
                ? min(maximum.y, max(minimum.y, scroll.contentOffset.y + delta.y))
                : scroll.contentOffset.y)
#if DEBUG
        recordViewportDiagnostic("settle.offset-calculated", measurements: [
            "delta.x": Double(delta.x), "delta.y": Double(delta.y),
            "minimum.x": Double(minimum.x), "minimum.y": Double(minimum.y),
            "maximum.x": Double(maximum.x), "maximum.y": Double(maximum.y),
            "target.x": Double(offset.x), "target.y": Double(offset.y)])
#endif
        guard abs(offset.x - scroll.contentOffset.x) >= 0.0001
                || abs(offset.y - scroll.contentOffset.y) >= 0.0001 else { return }
        scroll.setContentOffset(offset, animated: false)
#if DEBUG
        recordViewportDiagnostic("settle.after-offset")
#endif
        layoutIfNeeded()
#if DEBUG
        recordViewportDiagnostic("settle.after-layout")
#endif
    }

    /// Follow only the public documentView ancestry inside this PDFView.
    /// A missing native scroller is not replaced with a guessed hierarchy.
    private func documentScrollView() -> UIScrollView? {
        guard let documentView, documentView.isDescendant(of: self) else { return nil }
        var ancestor: UIView? = documentView
        while let view = ancestor, view !== self {
            if let scroll = view as? UIScrollView {
#if DEBUG
                viewportDiagnostic?.remember(documentView: documentView, scroll: scroll)
#endif
                return scroll
            }
            ancestor = view.superview
        }
        return nil
    }

    private static func hasActiveInteraction(in view: UIView) -> Bool {
        if let scroll = view as? UIScrollView {
            if scroll.isTracking || scroll.isDragging || scroll.isDecelerating { return true }
            if #available(iOS 17.4, *), scroll.isScrollAnimating { return true }
        }
        if view.gestureRecognizers?.contains(where: {
            ($0 is UIPanGestureRecognizer || $0 is UIPinchGestureRecognizer)
                && ($0.state == .began || $0.state == .changed)
        }) == true { return true }
        return view.subviews.contains { hasActiveInteraction(in: $0) }
    }
}

#endif
