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
            initialFrame = CGRect(x: 0, y: 0, width: width, height: 116)
        } else {
            initialFrame = .zero
        }
        let view = ReadrPDFNativeThumbnailView(frame: initialFrame)
        view.thumbnailSize = CGSize(width: 96, height: 128)
        view.layoutMode = .horizontal
        view.backgroundColor = .clear
        view.accessibilityIdentifier = "pdfThumbnailStrip"
        view.accessibilityLabel = "PDF page thumbnails"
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

/// Finish the pending native subtree while the existing attachment anchor is
/// still live. Ordinary thumbnail selection/layout does not capture an anchor.
@MainActor
private final class ReadrPDFNativeThumbnailView: PDFThumbnailView {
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
