// Adapted from Readr (MIT), acfa21a0, App/Views/PDF/PDFKitContainerView.swift.
// See docs/readr-ui/READR_NOTICE.md for the retained attribution.
#if canImport(UIKit)
import SwiftUI
import PDFKit

/// Native PDFKit thumbnails follow the live PDFView's selected page and
/// navigate that same view when tapped. PDFKit owns its thumbnail rendering
/// and cache; VReader adds no eager page bitmap array or OCR work.
struct ReadrPDFThumbnailStrip: UIViewRepresentable {
    let pdfView: PDFView?

    func makeUIView(context: Context) -> PDFThumbnailView {
        Self.makeNativeView(pdfView: pdfView)
    }

    func updateUIView(_ view: PDFThumbnailView, context: Context) {
        Self.synchronize(view, with: pdfView)
    }

    static func dismantleUIView(_ view: PDFThumbnailView, coordinator: ()) {
        disconnect(view)
    }

    static func makeNativeView(pdfView: PDFView?) -> PDFThumbnailView {
        // Give PDFKit the known strip geometry before connecting the document.
        // The SwiftUI host still owns the final frame, including later resizing.
        let initialFrame: CGRect
        if let width = pdfView?.bounds.width, width.isFinite, width > 0 {
            initialFrame = CGRect(x: 0, y: 0, width: width, height: ReadrPDFNativeSurfaceView.Layout.stripHeight)
        } else {
            initialFrame = .zero
        }
        let view = ReadrPDFNativeThumbnailView(frame: initialFrame)
        view.thumbnailSize = CGSize(width: 18, height: 26)
        view.layoutMode = .horizontal
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isAccessibilityElement = true
        view.accessibilityTraits.insert(.adjustable)
        view.accessibilityIdentifier = "pdfThumbnailStrip"
        view.accessibilityLabel = String(localized: "PDF page thumbnails")
        synchronize(view, with: pdfView)
        return view
    }

    static func synchronize(_ view: PDFThumbnailView, with pdfView: PDFView?) {
#if DEBUG
        (view as? ReadrPDFNativeThumbnailView)?.observedPDFView =
            ReadrPDFViewportDiagnostic.isEnabled ? pdfView as? ReadrPDFViewportView : nil
#endif
        // Reassignment resets native scroll selection. Only change identity
        // when the actual reader/document connection changed.
        if view.pdfView !== pdfView {
            if let previous = view.pdfView as? ReadrPDFViewportView,
               previous.attachedThumbnailView === view {
                previous.attachedThumbnailView = nil
            }
            if let liveView = pdfView as? ReadrPDFViewportView {
                liveView.preservingManualViewport {
                    view.pdfView = pdfView
                    liveView.attachedThumbnailView = view
                    if view.window != nil, view.window === liveView.window {
                        view.layoutIfNeeded()
                    }
                }
            } else { view.pdfView = pdfView }
        }
    }

    static func disconnect(_ view: PDFThumbnailView) {
        if let liveView = view.pdfView as? ReadrPDFViewportView {
            liveView.preservingManualViewport {
                if liveView.attachedThumbnailView === view {
                    liveView.attachedThumbnailView = nil
                }
                view.pdfView = nil
            }
        } else { view.pdfView = nil }
    }
}

/// Owns both native siblings. SwiftUI lays out this one surface; it never owns
/// or reparents either child. The document spans the window. Only controls
/// observe the safe area and the bilingual panel above the thumbnail strip.
@MainActor
final class ReadrPDFNativeSurfaceView: UIView {
    struct Layout {
        static let stripHeight: CGFloat = 44
        let bounds: CGRect
        let footerHeight: CGFloat
        let showsThumbnails: Bool

        init(bounds: CGRect, footerHeight: CGFloat, showsThumbnails: Bool) {
            self.bounds = bounds
            self.showsThumbnails = showsThumbnails
            let available = max(0, bounds.height - (showsThumbnails ? Self.stripHeight : 0))
            self.footerHeight = min(footerHeight.isFinite ? max(0, footerHeight) : 0,
                                    available)
        }

        var thumbnailHeight: CGFloat { showsThumbnails ? Self.stripHeight : 0 }
        var pageCountSlotWidth: CGFloat {
            showsThumbnails ? min(136, max(0, bounds.width - 204)) : 0
        }
        var controlsHeight: CGFloat {
            max(0, bounds.height - footerHeight - thumbnailHeight)
        }
        var pdfFrame: CGRect { bounds }
        var thumbnailFrame: CGRect {
            CGRect(x: bounds.minX, y: bounds.maxY - thumbnailHeight,
                   width: bounds.width, height: thumbnailHeight)
        }

        func structurallyDiffers(from previous: Layout) -> Bool {
            bounds.size != previous.bounds.size || footerHeight != previous.footerHeight
                || showsThumbnails != previous.showsThumbnails
        }
    }

    let pdfView: ReadrPDFViewportView
    private(set) var thumbnailView: PDFThumbnailView?
    private let pdfArea = UIView()
    private let pdfContent = UIView()
    private let thumbnailBackground = UIView()
    private let thumbnailSeparator = UIView()
    /// System material behind the strip and the native bottom bar.
    private let bottomBackdrop = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private var showsThumbnails = false
    private var thumbnailInsets = UIEdgeInsets.zero
    private var controlsInsets = UIEdgeInsets.zero
    private var appliedThumbnailFrame: CGRect?
    private var footerHeight: CGFloat = 0
    private var lastLayout: Layout?
    private var isLayingOutNativeSurface = false
    private var isInvalidated = false
    var onNativeLayout: (@MainActor () -> Void)?
    var onWillLeaveWindow: (@MainActor () -> Void)?
    var isPerformingNativeLayout: Bool { isLayingOutNativeSurface }

    init(pdfView: ReadrPDFViewportView) {
        self.pdfView = pdfView
        super.init(frame: .zero)
        backgroundColor = .clear
        // Child frames remain at their old geometry until our shared layout
        // scope begins. UIKit must not resize one sibling before that capture.
        autoresizesSubviews = false
        pdfArea.autoresizesSubviews = false
        pdfContent.autoresizesSubviews = false
        pdfArea.isAccessibilityElement = false
        pdfContent.isAccessibilityElement = false
        pdfArea.accessibilityIdentifier = "pdfReaderContainer"
        pdfContent.accessibilityIdentifier = "pdfReaderContent"
        bottomBackdrop.isUserInteractionEnabled = false
        bottomBackdrop.isHidden = true
        thumbnailBackground.isUserInteractionEnabled = false
        thumbnailSeparator.isUserInteractionEnabled = false
        addSubview(pdfArea)
        pdfArea.addSubview(pdfContent)
        pdfContent.addSubview(pdfView)
        addSubview(bottomBackdrop)
        addSubview(thumbnailBackground)
        addSubview(thumbnailSeparator)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func willMove(toWindow newWindow: UIWindow?) {
        // Capture before UIKit detaches the PDF and before the bridge clears
        // its weak connection. A later dismantle is only a guarded fallback.
        if window != nil, newWindow == nil, !isInvalidated { onWillLeaveWindow?() }
        super.willMove(toWindow: newWindow)
    }

    func updateBottomBackdrop(isVisible: Bool, isDark: Bool) {
        guard !isInvalidated else { return }
        bottomBackdrop.isHidden = !isVisible
        // The reader theme decides, not the app appearance.
        bottomBackdrop.overrideUserInterfaceStyle = isDark ? .dark : .light
    }

    func updatePresentation(showsThumbnails: Bool, thumbnailInsets: UIEdgeInsets = .zero,
                            controlsInsets: UIEdgeInsets = .zero, footerHeight: CGFloat,
                            hidesNativePDF: Bool,
                            thumbnailBackgroundColor: UIColor, separatorColor: UIColor) {
        guard !isInvalidated else { return }
        let reserve = footerHeight.isFinite ? max(0, footerHeight) : 0
        if self.showsThumbnails != showsThumbnails || self.footerHeight != reserve
            || self.thumbnailInsets != thumbnailInsets || self.controlsInsets != controlsInsets {
            self.controlsInsets = controlsInsets
            self.thumbnailInsets = thumbnailInsets
            self.showsThumbnails = showsThumbnails
            self.footerHeight = reserve
            setNeedsLayout()
        }
        // Reading View keeps the same loaded native document, while only its
        // PDF subtree loses hit testing, visibility and accessibility.
        pdfArea.alpha = hidesNativePDF ? 0 : 1
        pdfArea.isUserInteractionEnabled = !hidesNativePDF
        pdfArea.accessibilityElementsHidden = hidesNativePDF
        pdfArea.accessibilityIdentifier = hidesNativePDF ? nil : "pdfReaderContainer"
        pdfContent.accessibilityIdentifier = hidesNativePDF ? nil : "pdfReaderContent"
        thumbnailBackground.backgroundColor = thumbnailBackgroundColor
        thumbnailSeparator.backgroundColor = separatorColor
    }

    override func layoutSubviews() {
        guard !isInvalidated, !isLayingOutNativeSurface,
              bounds.minX.isFinite, bounds.minY.isFinite,
              bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0 else {
            super.layoutSubviews()
            return
        }
        let layout = Layout(bounds: bounds, footerHeight: footerHeight,
                            showsThumbnails: showsThumbnails)
        let structuralChange = lastLayout.map { layout.structurallyDiffers(from: $0) } ?? false
        isLayingOutNativeSurface = true
        defer { isLayingOutNativeSurface = false }
#if DEBUG
        pdfView.recordViewportDiagnostic("resume.owner.enter", measurements: [
            "structural": structuralChange ? 1 : 0,
            "owner.width": Double(layout.bounds.width), "owner.height": Double(layout.bounds.height),
            "footerHeight": Double(layout.footerHeight), "thumbnails": layout.showsThumbnails ? 1 : 0])
#endif
        let safe = bounds.inset(by: controlsInsets)
        let stripFrame = CGRect(x: safe.minX, y: safe.maxY - layout.thumbnailHeight,
                                width: safe.width, height: layout.thumbnailHeight)
        let canvas = stripFrame.inset(by: thumbnailInsets)
        if structuralChange || (layout.showsThumbnails && appliedThumbnailFrame != canvas) {
            pdfView.preservingManualViewport { self.completeNativeLayout(layout, stripFrame: stripFrame, canvas: canvas) }
        } else {
            // Ordinary native thumbnail navigation/layout owns its result.
            // No anchor is saved for same-size work or replayed on a later turn.
            completeNativeLayout(layout, stripFrame: stripFrame, canvas: canvas)
        }
#if DEBUG
        pdfView.recordViewportDiagnostic("resume.owner.children-complete")
#endif
        onNativeLayout?()
#if DEBUG
        pdfView.recordViewportDiagnostic("resume.owner.callback-complete")
#endif
    }

    private func completeNativeLayout(_ layout: Layout, stripFrame: CGRect, canvas: CGRect) {
        super.layoutSubviews()
        // Preserve the old conditional representable lifetime. A hidden strip
        // must not remain registered for PDFKit's later child layout work.
        if !layout.showsThumbnails, let strip = thumbnailView {
            ReadrPDFThumbnailStrip.disconnect(strip)
            strip.removeFromSuperview()
            thumbnailView = nil
        }
        if pdfArea.frame != layout.pdfFrame { pdfArea.frame = layout.pdfFrame }
        if pdfContent.frame != pdfArea.bounds { pdfContent.frame = pdfArea.bounds }
        if pdfView.frame != pdfContent.bounds { pdfView.frame = pdfContent.bounds }
        if layout.showsThumbnails, thumbnailView == nil {
            let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: pdfView)
            thumbnailView = strip
            addSubview(strip)
            bringSubviewToFront(thumbnailSeparator)
        }
        bottomBackdrop.frame = CGRect(x: bounds.minX, y: stripFrame.minY,
            width: bounds.width, height: max(0, bounds.maxY - stripFrame.minY))
        thumbnailBackground.isHidden = !layout.showsThumbnails
        thumbnailSeparator.isHidden = !layout.showsThumbnails
        if layout.showsThumbnails {
            thumbnailBackground.frame = stripFrame
            thumbnailSeparator.frame = CGRect(x: stripFrame.minX,
                y: stripFrame.minY,
                width: stripFrame.width, height: 0.5)
        }
        if let strip = thumbnailView {
            if strip.frame != canvas { strip.frame = canvas }
        }
        appliedThumbnailFrame = layout.showsThumbnails ? canvas : nil
        // Drain our known native children while the structural scope is live.
        // No private PDFKit descendants, delegates or navigation methods change.
        pdfView.layoutIfNeeded()
        if layout.showsThumbnails { thumbnailView?.layoutIfNeeded() }
        lastLayout = layout
    }

    func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        onNativeLayout = nil
        onWillLeaveWindow = nil
        if let strip = thumbnailView {
            ReadrPDFThumbnailStrip.disconnect(strip)
            strip.removeFromSuperview()
        }
        thumbnailView = nil
        lastLayout = nil
    }
}

/// Finish the pending native subtree while the existing attachment anchor is
/// still live. Ordinary thumbnail selection/layout does not capture an anchor.
@MainActor
private final class ReadrPDFNativeThumbnailView: PDFThumbnailView {
    // PDFKit owns drawing, the selected page, taps and horizontal dragging.
    // VoiceOver can step through the same live document without hitting a tiny page.
    override var accessibilityValue: String? {
        get {
            guard let page = pdfView?.currentPage, let document = pdfView?.document,
                  document.index(for: page) < document.pageCount else { return nil }
            return ReadrPDFPageIndicator.pageLabel(index: document.index(for: page), total: document.pageCount)
        }
        set { super.accessibilityValue = newValue }
    }

    override func accessibilityIncrement() { step(by: 1) }
    override func accessibilityDecrement() { step(by: -1) }

    private func step(by delta: Int) {
        guard let pdfView, let document = pdfView.document, let page = pdfView.currentPage else { return }
        let index = document.index(for: page)
        guard index < document.pageCount, (0..<document.pageCount).contains(index + delta),
              let destination = document.page(at: index + delta) else { return }
        pdfView.go(to: destination)
    }

    private var isLayingOutAttachment = false
    private var isChangingStructuralSize = false
#if DEBUG
    weak var observedPDFView: ReadrPDFViewportView?

    override func layoutSubviews() {
        record("thumbnail.layout.enter")
        super.layoutSubviews()
        record("thumbnail.layout.exit")
    }
#endif

    override var frame: CGRect {
        get { super.frame }
        set {
            preservingStructuralSize(from: super.frame.size, to: newValue.size) {
                self.setNativeFrame(newValue)
            }
        }
    }

    override var bounds: CGRect {
        get { super.bounds }
        set {
            preservingStructuralSize(from: super.bounds.size, to: newValue.size) {
                self.setNativeBounds(newValue)
            }
        }
    }

    private func setNativeFrame(_ value: CGRect) { super.frame = value }
    private func setNativeBounds(_ value: CGRect) { super.bounds = value }

    /// Only an attached strip's real size transition owns this synchronous
    /// anchor. Same-size layout, scrolling and ordinary selection pass through.
    private func preservingStructuralSize(from old: CGSize, to new: CGSize,
                                          during change: () -> Void) {
        guard !isChangingStructuralSize, old != new,
              old.width.isFinite, old.height.isFinite,
              new.width.isFinite, new.height.isFinite,
              old.width > 0, old.height > 0, new.width > 0, new.height > 0,
              let liveView = pdfView as? ReadrPDFViewportView,
              liveView.attachedThumbnailView === self,
              let attachedWindow = window, attachedWindow === liveView.window else {
            change()
            return
        }
        // A frame setter can also set bounds. Keep the outer scope alive through
        // PDF/strip settlement so nested setters cannot take a second anchor.
        isChangingStructuralSize = true
        defer { isChangingStructuralSize = false }
        liveView.preservingManualViewport {
            change()
            guard self.pdfView === liveView, liveView.attachedThumbnailView === self,
                  self.window === attachedWindow, liveView.window === attachedWindow else { return }
            self.layoutIfNeeded()
        }
    }

    override func didMoveToWindow() {
#if DEBUG
        record("thumbnail.window.enter")
#endif
        if window != nil, !isLayingOutAttachment,
           let liveView = pdfView as? ReadrPDFViewportView,
           window === liveView.window {
            isLayingOutAttachment = true
            defer { isLayingOutAttachment = false }
            liveView.preservingManualViewport {
                self.completeWindowAttachment()
            }
        } else {
            super.didMoveToWindow()
        }
#if DEBUG
        record("thumbnail.window.exit")
#endif
    }

    private func completeWindowAttachment() {
        super.didMoveToWindow()
        layoutIfNeeded()
    }

#if DEBUG
    private func record(_ event: String) {
        observedPDFView?.recordViewportDiagnostic(event, measurements: [
            "thumbnail.width": Double(bounds.width),
            "thumbnail.height": Double(bounds.height),
            "thumbnail.windowAttached": window == nil ? 0 : 1])
    }
#endif
}
#endif
