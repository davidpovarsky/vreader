// Purpose: Narrow main-actor PDFKit facade over the already-open/unlocked
// document shown by PDFView. No PDFKit object crosses the provider boundary.

#if canImport(PDFKit)
import PDFKit

@MainActor
final class AIPDFKitDocumentFacade: AIPDFDocumentFacading {
    private weak var document: PDFDocument?
    private weak var pdfView: PDFView?
    private let currentPageIndexProvider: (() -> Int?)?

    init(document: PDFDocument, pdfView: PDFView, currentPageIndexProvider: (() -> Int?)? = nil) {
        self.document = document
        self.pdfView = pdfView
        self.currentPageIndexProvider = currentPageIndexProvider
    }

    var pageCount: Int {
        document?.pageCount ?? 0
    }

    var currentPageIndex: Int? {
        guard let document, pdfView?.document === document, !document.isLocked else { return nil }
        // Reading view keeps PDFKit mounted at its original viewport. The
        // canonical host page is authoritative for narration and AI context.
        if let currentPageIndexProvider {
            guard let index = currentPageIndexProvider(), index >= 0, index < document.pageCount else { return nil }
            return index
        }
        guard let currentPage = pdfView?.currentPage else { return nil }
        let index = document.index(for: currentPage)
        return index == NSNotFound ? nil : index
    }

    var textExtractionUnavailableReason: String? {
        guard let document, pdfView?.document === document else { return String(localized: "Open this PDF to use AI text tools.") }
        if document.isLocked { return String(localized: "Unlock this PDF to use AI text tools.") }
        if !document.allowsCopying { return String(localized: "This PDF does not allow text extraction for AI.") }
        return nil
    }

    func text(forPage index: Int) async throws -> String {
        try Task.checkCancellation()
        guard let document, pdfView?.document === document, !document.isLocked,
              document.allowsCopying || document.allowsContentAccessibility else {
            throw AIDocumentProviderError.documentUnavailable
        }
        guard index >= 0, index < document.pageCount else { return "" }
        return try await ReadrPDFPageGeometry.text(in: document, at: index) {
            self.document === document && self.pdfView?.document === document && !document.isLocked
                && (document.allowsCopying || document.allowsContentAccessibility)
        }
    }

    func renderPageForOCR(index: Int, maxDimension: CGFloat) async throws -> CGImage? {
        try Task.checkCancellation()
        guard let document, !document.isLocked else {
            throw AIDocumentProviderError.documentUnavailable
        }
        guard index >= 0, index < document.pageCount, let page = document.page(at: index) else {
            return nil
        }
        let bounds = page.bounds(for: .mediaBox)
        let maxDim = max(100, min(maxDimension, 2048))
        let scale = min(maxDim / max(1, bounds.width), maxDim / max(1, bounds.height))
        let targetSize = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
        let thumbnail = page.thumbnail(of: targetSize, for: .mediaBox)
        return thumbnail.cgImage
    }

    #if canImport(UIKit)
    func highlightAnchor(page index: Int, range: NSRange) -> AnnotationAnchor? {
        guard textExtractionUnavailableReason == nil, let document, index >= 0, index < document.pageCount,
              let page = document.page(at: index),
              let span = ReadrPDFPageGeometry.model(for: page).span(for: range),
              ReadrPDFPageGeometry.selection(for: span, on: page) != nil else { return nil }
        let rects = PDFAnnotationBridge.normalizeRects(span.rectangles, pageBounds: page.bounds(for: .mediaBox))
        return rects.isEmpty ? nil : .pdf(page: index, rects: rects)
    }
    #endif

    func isAttached(to candidate: PDFDocument) -> Bool {
        document === candidate
    }

    func detach() {
        document = nil
        pdfView = nil
    }
}
#endif
