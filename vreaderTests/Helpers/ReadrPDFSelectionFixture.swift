#if canImport(UIKit)
import PDFKit
import UIKit

/// Native glyph-bearing PDF pages for selection/geometry integration tests.
/// Different media sizes expose accidental first-page normalization.
@MainActor
enum ReadrPDFSelectionFixture {
    static func document(texts: [String], font: UIFont = .systemFont(ofSize: 18)) throws -> PDFDocument {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        let data = renderer.pdfData { context in
            for (index, text) in texts.enumerated() {
                let bounds = CGRect(x: 0, y: 0, width: index == 0 ? 612 : 480,
                                    height: index == 0 ? 792 : 640)
                context.beginPage(withBounds: bounds, pageInfo: [:])
                (text as NSString).draw(
                    in: CGRect(x: 48, y: 64, width: bounds.width - 96, height: bounds.height - 128),
                    withAttributes: [.font: font]
                )
            }
        }
        guard let document = PDFDocument(data: data) else {
            throw FixtureError.invalidPDF
        }
        return document
    }

    static func selection(in document: PDFDocument, pages: [Int]) throws -> PDFSelection {
        let selection = PDFSelection(document: document)
        for index in pages {
            guard let page = document.page(at: index),
                  page.numberOfCharacters > 0,
                  let part = page.selection(for: NSRange(location: 0, length: page.numberOfCharacters)) else {
                throw FixtureError.missingText
            }
            selection.add(part)
        }
        return selection
    }

    static func view(document: PDFDocument) -> PDFView {
        let view = PDFView(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        view.document = document
        return view
    }

    private enum FixtureError: Error { case invalidPDF, missingText }
}
#endif
