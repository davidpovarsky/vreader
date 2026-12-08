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
        let view: PDFThumbnailView
#if DEBUG
        view = ReadrPDFViewportDiagnostic.isEnabled
            ? ReadrPDFDiagnosticThumbnailView(frame: initialFrame)
            : PDFThumbnailView(frame: initialFrame)
#else
        view = PDFThumbnailView(frame: initialFrame)
#endif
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
        (view as? ReadrPDFDiagnosticThumbnailView)?.observedPDFView = pdfView as? ReadrPDFViewportView
#endif
        // Reassignment resets native scroll selection. Only change identity
        // when the actual reader/document connection changed.
        if view.pdfView !== pdfView {
            if let liveView = pdfView as? ReadrPDFViewportView {
                liveView.preservingManualViewport { view.pdfView = pdfView }
            } else { view.pdfView = pdfView }
        }
    }

    static func disconnect(_ view: PDFThumbnailView) {
        if let liveView = view.pdfView as? ReadrPDFViewportView {
            liveView.preservingManualViewport { view.pdfView = nil }
        } else { view.pdfView = nil }
    }
}

#if DEBUG
/// Observation only: super receives the exact same native lifecycle call.
/// No viewport capture, restoration, navigation or deferred work is added here.
private final class ReadrPDFDiagnosticThumbnailView: PDFThumbnailView {
    weak var observedPDFView: ReadrPDFViewportView?

    override func layoutSubviews() {
        record("thumbnail.layout.enter")
        super.layoutSubviews()
        record("thumbnail.layout.exit")
    }

    override func didMoveToWindow() {
        record("thumbnail.window.enter")
        super.didMoveToWindow()
        record("thumbnail.window.exit")
    }

    private func record(_ event: String) {
        observedPDFView?.recordViewportDiagnostic(event, measurements: [
            "thumbnail.width": Double(bounds.width),
            "thumbnail.height": Double(bounds.height),
            "thumbnail.windowAttached": window == nil ? 0 : 1])
    }
}
#endif
#endif
