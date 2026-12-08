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
        let view = PDFThumbnailView()
        view.thumbnailSize = CGSize(width: 96, height: 128)
        view.layoutMode = .horizontal
        view.backgroundColor = .clear
        view.accessibilityIdentifier = "pdfThumbnailStrip"
        view.accessibilityLabel = "PDF page thumbnails"
        synchronize(view, with: pdfView)
        return view
    }

    static func synchronize(_ view: PDFThumbnailView, with pdfView: PDFView?) {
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
#endif
