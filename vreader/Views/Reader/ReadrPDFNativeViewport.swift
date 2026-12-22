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
        } else { view.openPage(page) }
        view.autoScales = autoScales
        return true
    }
}


extension PDFView {
    /// The reader's own request for a page. See `ReadrPDFViewportView.go(to:)`.
    func openPage(_ page: PDFPage) {
        if let view = self as? ReadrPDFViewportView { view.open(page) } else { go(to: page) }
    }
}

/// Keep the existing PDFKit surface and a measured page-to-view anchor while
/// SwiftUI changes its geometry. PDFDestination navigation has no view-space
/// anchor contract, so geometry restoration uses the document's native scroll
/// view and public coordinate conversions. No position is queued for later.
@MainActor
final class ReadrPDFViewportView: PDFView {
    /// The reader's SearchView/coordinator owns find operations on this live
    /// document. Keep PDFView's separate native find interaction disabled so
    /// its keyboard/responder UI cannot cancel or replace an owned query.
    /// Command-F remains ReaderTopChrome.onSearch; selection/navigation and
    /// every other PDFView interaction keep their existing implementation.
    override var isFindInteractionEnabled: Bool {
        get { super.isFindInteractionEnabled }
        set { super.isFindInteractionEnabled = false }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        super.isFindInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        super.isFindInteractionEnabled = false
    }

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
    var onWillPerformPublicNavigation: (@MainActor () -> Void)?
    private var geometryDepth = 0
    private var publicNavigationDepth = 0
    private var geometryViewport: ManualViewport?

    // A wider viewport can make a manual origin unreachable. Retain only
    // page coordinates, and only while the clamped presentation is unchanged.
    private struct LimitedOrigin {
        let desired: ManualViewport
        let observed: CGPoint
        let generation: UInt64
        let box: PDFDisplayBox
        let selectionBounds: CGRect?
        weak var window: UIWindow?
    }
    private var limitedOrigin: LimitedOrigin?
    private weak var extendedScroll: UIScrollView?
    private var rightInsetChange: (original: CGFloat, applied: CGFloat)?

    // Keep notification registration separate from PDFView's own observers.
    @MainActor
    private final class OriginCancellation: NSObject {
        weak var view: ReadrPDFViewportView?

        init(view: ReadrPDFViewportView, scroll: UIScrollView) {
            self.view = view
            super.init()
            scroll.panGestureRecognizer.addTarget(self, action: #selector(cancel))
            for name in [Notification.Name.PDFViewSelectionChanged, .PDFViewScaleChanged,
                         .PDFViewPageChanged, .PDFViewChangedHistory] {
                NotificationCenter.default.addObserver(self, selector: #selector(changed(_:)),
                                                       name: name, object: view)
            }
        }

        @objc private func changed(_ notification: Notification) {
            // PDFKit can publish delayed layout notifications with no change
            // in navigation, selection or scale. Check their live meaning.
            view?.invalidateChangedPresentation()
        }
        @objc private func cancel() { view?.discardLimitedOrigin() }
    }
    private var cancellation: OriginCancellation?

    private func invalidateChangedPresentation() {
        guard let saved = limitedOrigin, !isPreservingViewport, geometryDepth == 0 else { return }
        guard !autoScales, let page = currentPage,
              document?.index(for: page) == saved.desired.pageIndex,
              abs(scaleFactor - saved.desired.scaleFactor) < 0.0001,
              currentSelection?.bounds(for: page) == saved.selectionBounds else {
            discardLimitedOrigin()
            return
        }
    }

    func discardLimitedOrigin() {
        limitedOrigin = nil
        cancellation = nil
        let scroll = extendedScroll
        let change = rightInsetChange
        extendedScroll = nil
        rightInsetChange = nil
        // PDFKit may already have replaced its insets during a zoom or layout.
        if let scroll, let change, scroll.contentInset.right == change.applied {
            scroll.contentInset.right = change.original
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow !== window { discardLimitedOrigin() }
        super.willMove(toWindow: newWindow)
    }

    private func manualOrigin(_ live: CGPoint, index: Int, connection: ReadrPDFViewConnection) -> CGPoint {
        guard let saved = limitedOrigin else { return live }
        guard !autoScales, saved.window === window, saved.generation == connection.generation,
              let page = currentPage, currentSelection?.bounds(for: page) == saved.selectionBounds,
              saved.box == displayBox, saved.desired.documentIdentity == connection.documentIdentity,
              saved.desired.pageIndex == index, abs(saved.desired.scaleFactor - scaleFactor) < 0.0001,
              !Self.hasActiveInteraction(in: self),
              abs(live.x - saved.observed.x) * scaleFactor < 0.5,
              abs(live.y - saved.observed.y) * scaleFactor < 0.5 else {
            discardLimitedOrigin()
            return live
        }
        return saved.desired.pointInPage
    }

    /// The bars overlay this view, and their constant room is the scroll view's
    /// content inset. PDFKit adds `safeAreaInsets` to that inset when it places
    /// a page, which opened documents one bar height too low, so with a
    /// clearance it is told there is none.
    var viewportClearance: ReaderViewportClearance? {
        didSet { if viewportClearance != oldValue { setNeedsLayout() } }
    }
    var areBarsShown = true {
        didSet { if areBarsShown != oldValue { setNeedsLayout() } }
    }
    private var appliedClearance: ReaderViewportClearance?
    private var documentStart = ReaderDocumentStart()
    private weak var startDocument: PDFDocument?
    private weak var observedScroll: UIScrollView?
    private var scrollObservations: [NSKeyValueObservation] = []
    private var isReconcilingViewport = false

    override var safeAreaInsets: UIEdgeInsets {
        viewportClearance == nil ? super.safeAreaInsets : .zero
    }

    /// PDFKit also changes the inset and offset outside this view's layout, for
    /// example when the bars change the live safe area. Observe the scroll view
    /// itself instead of waiting for a layout pass that may never come.
    private func observe(_ scroll: UIScrollView) {
        guard observedScroll !== scroll else { return }
        observedScroll = scroll
        appliedClearance = nil
        let reconcile: @Sendable () -> Void = { [weak self] in
            MainActor.assumeIsolated { self?.reconcileViewport() }
        }
        scrollObservations = [
            scroll.observe(\.contentInset) { _, _ in reconcile() },
            scroll.observe(\.contentOffset) { _, _ in reconcile() }
        ]
    }

    private func reconcileViewport() {
        guard let viewportClearance, !isReconcilingViewport,
              let scroll = documentScrollView() else { return }
        isReconcilingViewport = true
        defer { isReconcilingViewport = false }
        observe(scroll)
        if startDocument !== document {
            startDocument = document
            documentStart = ReaderDocumentStart()
        }
        if scroll.contentInsetAdjustmentBehavior != .never {
            scroll.contentInsetAdjustmentBehavior = .never
        }
        // The automatic style tints the whole bar with the reader's page colour and ends in a line,
        // which looks like an opaque bar over a white page. The soft one reaches further down, so
        // it is used only under shown bars: without them it would blur the first line of text.
        let edgeStyle: UIScrollEdgeEffect.Style = areBarsShown ? .soft : .automatic
        if scroll.topEdgeEffect.style != edgeStyle { scroll.topEdgeEffect.style = edgeStyle }
        let fillsViewport = scroll.contentSize.height + viewportClearance.top
            + viewportClearance.bottom >= scroll.bounds.height
        let top = ReaderViewportGeometry.reservedInset(current: scroll.contentInset.top,
            applied: appliedClearance?.top, wanted: viewportClearance.top, fillsViewport: fillsViewport)
        let bottom = ReaderViewportGeometry.reservedInset(current: scroll.contentInset.bottom,
            applied: appliedClearance?.bottom, wanted: viewportClearance.bottom, fillsViewport: fillsViewport)
        if scroll.contentInset.top != top { scroll.contentInset.top = top }
        if scroll.contentInset.bottom != bottom { scroll.contentInset.bottom = bottom }
        appliedClearance = viewportClearance
        // Navigation and structural changes own the offset until they finish.
        guard !isPreservingViewport, publicNavigationDepth == 0, geometryDepth == 0 else { return }
        if let offset = documentStart.correction(offset: scroll.contentOffset.y, insetTop: top,
            firstPageTop: max(0, pageBreakMargins.top) * scaleFactor,
            isInteracting: Self.isMoving(scroll)) {
            scroll.contentOffset.y = offset
        }
    }

    private static func isMoving(_ scroll: UIScrollView) -> Bool {
        scroll.isTracking || scroll.isDragging || scroll.isDecelerating
            || scroll.isZooming || scroll.isZoomBouncing || scroll.isScrollAnimating
    }

    /// A fitted document has no manual anchor. When a change leaves its layout
    /// alone, as the thumbnail strip does, its offset must stay the same too.
    private func preservingFittedOffset(during change: () -> Void) {
        guard viewportClearance != nil, autoScales, let scroll = documentScrollView(),
              !Self.isMoving(scroll) else { change(); return }
        let offset = scroll.contentOffset
        let content = scroll.contentSize
        let size = scroll.bounds.size
        change()
        if autoScales, documentScrollView() === scroll, scroll.contentSize == content,
           scroll.bounds.size == size, scroll.contentOffset != offset, !Self.isMoving(scroll) {
            scroll.contentOffset = offset
        }
    }

    private var isPreservingViewport = false
    private var isViewportPreservationActive = true
#if DEBUG
    private let viewportDiagnostic = ReadrPDFViewportDiagnostic.makeIfEnabled()
    var viewportDiagnosticSnapshot: ReadrPDFViewportDiagnosticSnapshot? { viewportDiagnostic?.snapshot }

    func recordViewportDiagnostic(_ event: String, measurements: [String: Double] = [:]) {
        viewportDiagnostic?.record(event, view: self, measurements: measurements)
    }

#endif

    override func layoutSubviews() {
#if DEBUG
        recordViewportDiagnostic("pdf.layout.enter")
#endif
        super.layoutSubviews()
        reconcileViewport()
#if DEBUG
        recordViewportDiagnostic("pdf.layout.exit")
#endif
    }

    override var frame: CGRect {
        willSet { beginGeometryChange(from: frame.size, to: newValue.size) }
        didSet { finishGeometryChange() }
    }

    override var bounds: CGRect {
        willSet { beginGeometryChange(from: bounds.size, to: newValue.size) }
        didSet { finishGeometryChange() }
    }

    // A public destination can move within the same page and scale without
    // changing PDFKit's page/history/scale notification state. Cancel an
    // outstanding initial resume before super can begin that newer movement.
    override func go(to destination: PDFDestination) {
        publicNavigationDepth += 1
        defer { finishPublicNavigation() }
        willPerformPublicNavigation()
        super.go(to: destination)
    }

    override func go(to page: PDFPage) {
        // Laying out the attached strip again makes PDFKit "go" to the page already in view, which
        // moved a reader standing between two pages to its top, as when closing the strip. The
        // reader's own navigation comes through `open(_:)`; another page is always honoured.
        if !isOpeningPage, attachedThumbnailView != nil, page === currentPage { return }
        publicNavigationDepth += 1
        defer { finishPublicNavigation() }
        willPerformPublicNavigation()
        super.go(to: page)
    }

    private var isOpeningPage = false

    /// Shows the top of a page, also of the one already in view.
    func open(_ page: PDFPage) {
        isOpeningPage = true
        defer { isOpeningPage = false }
        go(to: page)
    }

    private func finishPublicNavigation() {
        publicNavigationDepth -= 1
        defer {
            if publicNavigationDepth == 0, !isPreservingViewport, geometryDepth == 0 {
                documentStart.didNavigate()
                reconcileViewport()
            }
        }
        guard publicNavigationDepth == 0, isViewportPreservationActive,
              !isPreservingViewport, geometryDepth == 0,
              let strip = attachedThumbnailView, strip.pdfView === self,
              let attachedWindow = window, strip.window === attachedWindow,
              !Self.hasActiveInteraction(in: strip) else { return }
        // Preserve the result of this NEW native navigation, including a
        // same-page destination or native thumbnail tap. Never reuse a saved
        // resume or an earlier structural anchor. Nested PDFKit go calls
        // during settlement still execute, but cannot begin another settle.
        let allowsAutomaticFit = autoScales
        let viewport = captureManualViewport(allowingAutomaticFit: allowsAutomaticFit)
        _ = settle(viewport, allowingAutomaticFit: allowsAutomaticFit)
    }

    private func willPerformPublicNavigation() {
        guard isViewportPreservationActive, !isPreservingViewport,
              geometryDepth == 0 else { return }
        discardLimitedOrigin()
        onWillPerformPublicNavigation?()
    }

    /// Capture while the mounted reader still owns its live view. The saved
    /// point is page-space at the viewport origin, not an internal scroll offset.
    func capturePresentationResume() -> ReadrPDFPresentationResume? {
        guard isViewportPreservationActive, !isPreservingViewport, geometryDepth == 0,
              window != nil, !accessibilityElementsHidden,
              let connection = viewportConnection, connection.pdfView === self,
              let identity = connection.documentIdentity,
              let document, !document.isLocked, let page = currentPage,
              bounds.minX.isFinite, bounds.minY.isFinite,
              bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0,
              scaleFactor.isFinite, scaleFactor > 0 else { return nil }
        isPreservingViewport = true
        defer { isPreservingViewport = false }
        let index = document.index(for: page)
        guard index != NSNotFound, index >= 0, index < document.pageCount else { return nil }
        let point = manualOrigin(convert(bounds.origin, to: page), index: index, connection: connection)
        let value = ReadrPDFPresentationResume(pageIndex: index, pageCount: document.pageCount,
            pointX: Double(point.x), pointY: Double(point.y), scaleFactor: Double(scaleFactor),
            autoScales: autoScales, displayBox: Int(displayBox.rawValue))
        guard connection.pdfView === self, connection.documentIdentity == identity,
              self.document === document else { return nil }
        return value.isValid ? value : nil
    }

    var nativePresentationPanGestureRecognizer: UIPanGestureRecognizer? {
        documentScrollView()?.panGestureRecognizer
    }

    var isReadyForPresentationResume: Bool {
        guard isViewportPreservationActive, !isPreservingViewport, geometryDepth == 0,
              window != nil, let document, !document.isLocked,
              bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0,
              let scroll = documentScrollView() else { return false }
        return scroll.bounds.width.isFinite && scroll.bounds.height.isFinite
            && scroll.bounds.width > 0 && scroll.bounds.height > 0
            && scroll.contentSize.width.isFinite && scroll.contentSize.height.isFinite
            && scroll.contentSize.width > 0 && scroll.contentSize.height > 0
    }

    /// One initial restoration after the NEW document and owned surface have
    /// actual layout. Construct the transient identity from this connection;
    /// neither the old UUID nor a PDFKit object crosses the persistence seam.
    @discardableResult
    func restorePresentationResume(_ value: ReadrPDFPresentationResume) -> Bool {
#if DEBUG
        recordViewportDiagnostic("resume.restore.enter", measurements: [
            "page": Double(value.pageIndex), "point.x": value.pointX, "point.y": value.pointY,
            "scale": value.scaleFactor, "automatic": value.autoScales ? 1 : 0])
#endif
        guard value.isValid, isViewportPreservationActive, !isPreservingViewport,
              geometryDepth == 0, window != nil, !accessibilityElementsHidden,
              !Self.hasActiveInteraction(in: self),
              let connection = viewportConnection, connection.pdfView === self,
              let identity = connection.documentIdentity,
              let document, !document.isLocked, document.pageCount == value.pageCount,
              Int(displayBox.rawValue) == value.displayBox,
              let page = document.page(at: value.pageIndex), currentPage === page,
              bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0, documentScrollView() != nil else {
#if DEBUG
            recordViewportDiagnostic("resume.restore.rejected")
#endif
            return false
        }
        discardLimitedOrigin()
        guard let before = capturePresentationResume(), before.pageIndex == value.pageIndex else {
#if DEBUG
            recordViewportDiagnostic("resume.restore.capture-rejected")
#endif
            return false
        }
#if DEBUG
        recordViewportDiagnostic("resume.restore.before", measurements: [
            "page": Double(before.pageIndex), "point.x": before.pointX, "point.y": before.pointY,
            "scale": before.scaleFactor, "automatic": before.autoScales ? 1 : 0])
#endif
        let previousMinimum = minScaleFactor
        let previousMaximum = maxScaleFactor

        @MainActor func place(_ candidate: ReadrPDFPresentationResume,
                              restoringOriginalLimits: Bool = false) -> Bool {
            guard connection.pdfView === self, connection.documentIdentity == identity,
                  self.document === document, !Self.hasActiveInteraction(in: self) else {
#if DEBUG
                recordViewportDiagnostic("resume.place.rejected", measurements: [
                    "rollback": restoringOriginalLimits ? 1 : 0])
#endif
                return false
            }
            @MainActor func initializeNativeScale() {
                isPreservingViewport = true
                defer { isPreservingViewport = false }
                if restoringOriginalLimits {
                    minScaleFactor = previousMinimum
                    maxScaleFactor = previousMaximum
                }
                autoScales = candidate.autoScales
                if !candidate.autoScales {
                    // Expand only to the scale captured from the old view.
                    // Automatic fit instead uses this new layout's native fit.
                    let scale = CGFloat(candidate.scaleFactor)
                    let lower = minScaleFactor.isFinite && minScaleFactor > 0 ? minScaleFactor : scale
                    let upper = maxScaleFactor.isFinite && maxScaleFactor > 0 ? maxScaleFactor : scale
                    minScaleFactor = min(lower, scale)
                    maxScaleFactor = max(upper, scale)
                    scaleFactor = scale
                }
                layoutIfNeeded()
                attachedThumbnailView?.layoutIfNeeded()
            }
            initializeNativeScale()
            guard connection.pdfView === self, connection.documentIdentity == identity,
                  self.document === document, scaleFactor.isFinite, scaleFactor > 0 else {
#if DEBUG
                recordViewportDiagnostic("resume.place.scale-rejected", measurements: [
                    "rollback": restoringOriginalLimits ? 1 : 0])
#endif
                return false
            }
            let viewport = ManualViewport(documentIdentity: identity, pageIndex: candidate.pageIndex,
                pointInPage: CGPoint(x: CGFloat(candidate.pointX), y: CGFloat(candidate.pointY)),
                pointInView: bounds.origin, boundsOrigin: bounds.origin,
                scaleFactor: candidate.autoScales ? scaleFactor : CGFloat(candidate.scaleFactor))
            // A saved origin may lie in the gutter, but the visible rect
            // must still intersect the canonical page at this manual zoom.
            let pageRect = convert(page.bounds(for: displayBox), from: page)
            let origin = convert(viewport.pointInPage, from: page)
            let canDefer = !restoringOriginalLimits && !candidate.autoScales
                && pageRect.intersects(CGRect(origin: origin, size: bounds.size))
            let settled = settle(viewport, allowingAutomaticFit: candidate.autoScales,
                                 structural: canDefer)
            // Only a measured constraint can substitute for an exact placement.
            isPreservingViewport = true
            defer { isPreservingViewport = false }
            let actualPoint = convert(viewport.pointInPage, from: page)
            let exact = settled && abs(actualPoint.x - bounds.minX) < 0.5
                && abs(actualPoint.y - bounds.minY) < 0.5
            let constrained = canDefer && limitedOrigin?.desired.pointInPage == viewport.pointInPage
            let succeeded = (exact || constrained) && isViewportPreservationActive && connection.pdfView === self
                && connection.documentIdentity == identity && self.document === document
                && currentPage === page && actualPoint.x.isFinite && actualPoint.y.isFinite
                && autoScales == candidate.autoScales
                && (candidate.autoScales || abs(Double(scaleFactor) - candidate.scaleFactor) < 0.001)
#if DEBUG
            recordViewportDiagnostic("resume.place.result", measurements: [
                "rollback": restoringOriginalLimits ? 1 : 0, "settled": settled ? 1 : 0,
                "succeeded": succeeded ? 1 : 0,
                "actual.x": Double(actualPoint.x), "actual.y": Double(actualPoint.y),
                "storedTarget.x": Double(viewport.pointInView.x), "storedTarget.y": Double(viewport.pointInView.y)])
#endif
            if !succeeded { discardLimitedOrigin() }
            return succeeded
        }
        if place(value) {
            return true
        }
#if DEBUG
        var rollbackAttempted = false
#endif
        // One synchronous rollback to the observed new-reader presentation.
        // This is not another attempt at the cached anchor and never queues
        // navigation. The coordinator suppresses transient page publication.
        if connection.pdfView === self, connection.documentIdentity == identity,
           self.document === document, !Self.hasActiveInteraction(in: self) {
#if DEBUG
            rollbackAttempted = true
            let rollbackSucceeded = place(before, restoringOriginalLimits: true)
            recordViewportDiagnostic("resume.rollback.result", measurements: [
                "succeeded": rollbackSucceeded ? 1 : 0])
#else
            _ = place(before, restoringOriginalLimits: true)
#endif
        }
#if DEBUG
        recordViewportDiagnostic("resume.restore.failed", measurements: [
            "rollbackAttempted": rollbackAttempted ? 1 : 0])
#endif
        return false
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
        preservingFittedOffset(during: change)
#if DEBUG
        recordViewportDiagnostic("attachment.scope.after-change")
#endif
        isPreservingViewport = false
        settle(viewport, structural: true)
        reconcileViewport()
#if DEBUG
        recordViewportDiagnostic("attachment.scope.after-settle")
#endif
    }

    func invalidateViewportPreservation() {
        scrollObservations = []
        observedScroll = nil
        discardLimitedOrigin()
        isViewportPreservationActive = false
        onWillPerformPublicNavigation = nil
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
        settle(viewport, structural: true)
        reconcileViewport()
    }

    private func captureManualViewport(allowingAutomaticFit: Bool = false) -> ManualViewport? {
        guard isViewportPreservationActive, !isPreservingViewport,
              window != nil, !accessibilityElementsHidden, (!autoScales || allowingAutomaticFit),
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
        let pointInPage = manualOrigin(convert(pointInView, to: page), index: index, connection: connection)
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

    @discardableResult
    private func settle(_ viewport: ManualViewport?, allowingAutomaticFit: Bool = false,
                        structural: Bool = false) -> Bool {
        guard let viewport, isViewportPreservationActive, !isPreservingViewport,
              let attachedWindow = window, !accessibilityElementsHidden,
              (!autoScales || allowingAutomaticFit),
              !Self.hasActiveInteraction(in: self),
              let connection = viewportConnection, connection.pdfView === self,
              connection.documentIdentity == viewport.documentIdentity,
              let document, viewport.pageIndex >= 0, viewport.pageIndex < document.pageCount,
              let page = document.page(at: viewport.pageIndex) else { return false }
        isPreservingViewport = true
        defer { isPreservingViewport = false }
        discardLimitedOrigin()
        defer {
            if limitedOrigin == nil, extendedScroll != nil { discardLimitedOrigin() }
        }
        if !allowingAutomaticFit && (!scaleFactor.isFinite || abs(scaleFactor - viewport.scaleFactor) >= 0.0001) {
            scaleFactor = viewport.scaleFactor
        }
        let settledBounds = bounds
        let settledAutomaticFit = autoScales
        let initialAttachedStrip = attachedThumbnailView
        let strip = initialAttachedStrip.flatMap {
            $0.pdfView === self && $0.window === attachedWindow ? $0 : nil
        }

        @MainActor func contextIsValid(checkingInteraction: Bool = true) -> Bool {
            guard isViewportPreservationActive, window === attachedWindow,
                  !accessibilityElementsHidden, viewportConnection === connection,
                  connection.pdfView === self,
                  connection.documentIdentity == viewport.documentIdentity,
                  self.document === document, bounds == settledBounds,
                  attachedThumbnailView === initialAttachedStrip,
                  bounds.width.isFinite, bounds.height.isFinite,
                  bounds.width > 0, bounds.height > 0,
                  autoScales == settledAutomaticFit,
                  scaleFactor.isFinite, scaleFactor > 0,
                  abs(scaleFactor - viewport.scaleFactor) < 0.0001 else { return false }
            if let strip {
                guard strip.pdfView === self,
                      strip.window === attachedWindow else { return false }
            }
            if checkingInteraction {
                guard !Self.hasActiveInteraction(in: self) else { return false }
                if let strip {
                    guard !Self.hasActiveInteraction(in: strip) else { return false }
                }
            }
            return true
        }

        @MainActor func drainThumbnailSubtree(_ view: UIView) -> Bool {
            guard contextIsValid(checkingInteraction: false) else { return false }
            view.layoutIfNeeded()
            guard contextIsValid(checkingInteraction: false) else { return false }
            // A thumbnail descendant may remain dirty after its root's own
            // layout callback. Walk only this attached public UIView subtree.
            for child in view.subviews {
                guard child.superview === view else { continue }
                guard drainThumbnailSubtree(child) else { return false }
            }
            return true
        }

        // Final offset changes can dirty thumbnail descendants. Complete
        // their native layout inside this same transaction, then correct only
        // the measured residual. Never queue an anchor or silently accept an
        // unstable/clamped result. Three synchronous passes bound the work.
        for pass in 0..<3 {
            guard contextIsValid() else { return false }
            layoutIfNeeded()
            if let strip, !drainThumbnailSubtree(strip) { return false }
            guard contextIsValid(), let scroll = documentScrollView() else { return false }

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
            guard contextIsValid(),
                  scroll.contentSize.width.isFinite, scroll.contentSize.height.isFinite,
                  scroll.bounds.width.isFinite, scroll.bounds.height.isFinite,
                  scroll.bounds.width > 0, scroll.bounds.height > 0,
                  inset.left.isFinite, inset.right.isFinite,
                  inset.top.isFinite, inset.bottom.isFinite else { return false }
            let minimum = CGPoint(x: -inset.left, y: -inset.top)
            let maximum = CGPoint(
                x: max(minimum.x, scroll.contentSize.width - scroll.bounds.width + inset.right),
                y: max(minimum.y, scroll.contentSize.height - scroll.bounds.height + inset.bottom))
            guard delta.x.isFinite, delta.y.isFinite,
                  minimum.x.isFinite, minimum.y.isFinite,
                  maximum.x.isFinite, maximum.y.isFinite,
                  scroll.contentOffset.x.isFinite, scroll.contentOffset.y.isFinite else { return false }
            // When content fits on an axis, PDFKit owns its centering/alignment.
            let requested = CGPoint(x: scroll.contentOffset.x + delta.x,
                                    y: scroll.contentOffset.y + delta.y)
            // Rotation can leave a zoomed, still-scrollable page with less
            // horizontal travel than its previous origin. Give just that
            // origin room until the next resize or deliberate navigation.
            // Fully fitting pages keep PDFKit's native centering.
            if structural, !autoScales, pass == 0, currentPage === page,
               scroll.contentSize.width > scroll.bounds.width,
               requested.x > maximum.x + 0.5, requested.x < scroll.contentSize.width,
               requested.x.isFinite {
                let original = scroll.contentInset.right
                let applied = original + (requested.x - maximum.x)
                extendedScroll = scroll
                rightInsetChange = (original, applied)
                scroll.contentInset.right = applied
                continue // Re-measure after UIKit has applied the inset.
            }
            let offset = CGPoint(
                x: maximum.x > minimum.x
                    ? min(maximum.x, max(minimum.x, requested.x))
                    : scroll.contentOffset.x,
                y: maximum.y > minimum.y
                    ? min(maximum.y, max(minimum.y, requested.y))
                    : scroll.contentOffset.y)
#if DEBUG
            recordViewportDiagnostic("settle.offset-calculated", measurements: [
                "actual.view.x": Double(actual.x), "actual.view.y": Double(actual.y),
                "desired.view.x": Double(desired.x), "desired.view.y": Double(desired.y),
                "actual.scroll.x": Double(actualInScroll.x), "actual.scroll.y": Double(actualInScroll.y),
                "desired.scroll.x": Double(desiredInScroll.x), "desired.scroll.y": Double(desiredInScroll.y),
                "delta.x": Double(delta.x), "delta.y": Double(delta.y),
                "minimum.x": Double(minimum.x), "minimum.y": Double(minimum.y),
                "maximum.x": Double(maximum.x), "maximum.y": Double(maximum.y),
                "target.x": Double(offset.x), "target.y": Double(offset.y)])
#endif
            if abs(offset.x - scroll.contentOffset.x) >= 0.0001
                || abs(offset.y - scroll.contentOffset.y) >= 0.0001 {
                scroll.setContentOffset(offset, animated: false)
#if DEBUG
                recordViewportDiagnostic("settle.after-offset")
#endif
            }
            layoutIfNeeded()
            if let strip, !drainThumbnailSubtree(strip) { return false }
#if DEBUG
            recordViewportDiagnostic("settle.after-layout")
#endif
            guard contextIsValid(), documentScrollView() === scroll else { return false }
            let settledPoint = convert(viewport.pointInPage, from: page)
            guard contextIsValid(), settledPoint.x.isFinite, settledPoint.y.isFinite else { return false }
            if abs(settledPoint.x - desired.x) < 0.5
                && abs(settledPoint.y - desired.y) < 0.5 {
                if extendedScroll === scroll {
                    limitedOrigin = LimitedOrigin(desired: viewport, observed: convert(bounds.origin, to: page),
                        generation: connection.generation, box: displayBox,
                        selectionBounds: currentSelection?.bounds(for: page), window: window)
                    cancellation = OriginCancellation(view: self, scroll: scroll)
                }
                return true
            }
            // Each residual must be accounted for by the measured scroll
            // limit. Never accept an unrelated layout failure on the other axis.
            if pass == 2, structural, !autoScales, currentPage === page {
                let final = convert(settledPoint, to: scroll)
                let target = convert(desired, to: scroll)
                let overflow = CGPoint(x: requested.x - offset.x, y: requested.y - offset.y)
                guard abs(overflow.x) >= 0.5 || abs(overflow.y) >= 0.5,
                      abs(final.x - target.x - overflow.x) < 0.5,
                      abs(final.y - target.y - overflow.y) < 0.5 else { return false }
                let observed = convert(bounds.origin, to: page)
                if observed.x.isFinite, observed.y.isFinite, contextIsValid() {
                    limitedOrigin = LimitedOrigin(desired: viewport, observed: observed,
                        generation: connection.generation, box: displayBox,
                        selectionBounds: currentSelection?.bounds(for: page), window: window)
                    cancellation = OriginCancellation(view: self, scroll: scroll)
                }
            }
        }
        return false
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
