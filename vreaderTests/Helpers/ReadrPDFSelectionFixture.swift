#if canImport(UIKit)
import CoreText
import PDFKit
import UIKit

/// Native glyph-bearing PDF pages for selection/geometry integration tests.
/// Different media sizes expose accidental first-page normalization.
@MainActor
enum ReadrPDFSelectionFixture {
    static func document(texts: [String], font: UIFont = .systemFont(ofSize: 18),
                         link: (source: Int, bounds: CGRect, target: Int)? = nil) throws -> PDFDocument {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        let data = renderer.pdfData { context in
            for (index, text) in texts.enumerated() {
                let bounds = CGRect(x: 0, y: 0, width: index == 0 ? 612 : 480,
                                    height: index == 0 ? 792 : 640)
                context.beginPage(withBounds: bounds, pageInfo: [:])
                // Named destinations survive a PDFKit dataRepresentation round trip.
                if let link {
                    let name = "fixture-target" as CFString
                    if index == link.source {
                        context.cgContext.setDestination(name, for: link.bounds)
                    }
                    if index == link.target {
                        context.cgContext.addDestination(name, at: .zero)
                    }
                }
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

    /// Two columns with staggered baselines, then a different page, then an
    /// excluded control page. Numeric line markers give tests independent
    /// evidence of where PDFKit's selection actually reached.
    static func hebrewColumnsDocument() throws -> PDFDocument {
        guard let font = UIFont(name: "ArialHebrew", size: 19) else { throw FixtureError.missingHebrewFont }
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
        let pages: [[(text: String, right: CGFloat, baseline: CGFloat)]] = [
            [
                ("שָׁלוֹם עוֹלָם 58101", 560, 704),
                ("הַיּוֹצֵא מִן הַכְּלָל 58102", 560, 664),
                ("קוֹל מֵהַטּוּר הַיְמָנִי 58103", 560, 520),
                ("שָׁלוֹם עוֹלָם 58201", 255, 683),
                ("אוֹר בַּטּוּר הַשֵּׂמָאלִי 58202", 255, 643),
                ("סוֹף הַטּוּר לְמַטָּה 58203", 255, 500)
            ],
            [
                ("שָׁלוֹם עוֹלָם 58301", 560, 704),
                ("טוּר רִאשׁוֹן בָּעַמּוּד 58302", 560, 664),
                ("שָׁלוֹם עוֹלָם 58401", 255, 683),
                ("טוּר שֵׁנִי בָּעַמּוּד 58402", 255, 643)
            ],
            [("שָׁלוֹם עוֹלָם 58501", 560, 704)]
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        let data = renderer.pdfData { rendererContext in
            for lines in pages {
                rendererContext.beginPage()
                let context = rendererContext.cgContext
                context.saveGState()
                context.translateBy(x: 0, y: bounds.height)
                context.scaleBy(x: 1, y: -1)
                context.textMatrix = .identity
                for source in lines {
                    let line = CTLineCreateWithAttributedString(
                        NSAttributedString(string: source.text, attributes: attributes) as CFAttributedString)
                    let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                    context.textPosition = CGPoint(x: source.right - width, y: source.baseline)
                    CTLineDraw(line, context)
                }
                context.restoreGState()
            }
        }
        guard let document = PDFDocument(data: data) else { throw FixtureError.invalidPDF }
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

    private enum FixtureError: Error { case invalidPDF, missingText, missingHebrewFont }
}
#endif
