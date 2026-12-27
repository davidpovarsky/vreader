// Purpose: Extracts text from PDF documents using PDFKit for search indexing.
// Each page becomes one TextUnit with sourceUnitId "pdf:page:<N>".
//
// Key decisions:
// - Uses PDFKit (system framework, no dependencies).
// - Pages are zero-indexed to match Locator.page convention.
// - Empty pages are included (empty text) to maintain page index alignment.
//
// @coordinates-with SearchTextExtractor.swift

import Foundation
import PDFKit

/// Extracts text from PDF documents for search indexing.
struct PDFTextExtractor: SearchTextExtractor {

    @MainActor
    func extractTextUnits(
        from url: URL,
        fingerprint: DocumentFingerprint
    ) async throws -> [TextUnit] {
        guard let document = PDFDocument(url: url) else {
            throw PDFTextExtractorError.cannotOpenPDF(url.lastPathComponent)
        }

        guard !document.isLocked, document.allowsCopying else {
            throw PDFTextExtractorError.cannotOpenPDF(url.lastPathComponent)
        }
        return try await ReadrPDFPageScan().reduce(count: document.pageCount, into: [TextUnit](),
            read: { index in
                try await ReadrPDFPageGeometry.content(in: document, at: index) {
                    !document.isLocked && document.allowsCopying
                }
            }, consume: { units, index, content in
                units.append(TextUnit(sourceUnitId: "pdf:page:\(index)", text: content.text,
                                      sectionBreaks: content.sectionBreaks))
            })
    }
}

/// Errors during PDF text extraction.
enum PDFTextExtractorError: Error, Sendable {
    case cannotOpenPDF(String)
}
