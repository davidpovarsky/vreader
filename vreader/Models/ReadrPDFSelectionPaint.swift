import CoreGraphics
import Foundation

// Purpose: The lines and the two handle positions of a corrected PDF
// selection, in page coordinates. PDFKit draws one continuous native range,
// which covers other lines when the PDF stores its words out of order.
// @coordinates-with ReadrPDFSelectionPainter.swift, ReadrPDFSelectionSnapshot.swift
struct ReadrPDFSelectionPaint: Sendable, Equatable {
    struct End: Sendable, Equatable {
        /// Zero width, on the outer side of the selected text.
        let caret: CGRect
        /// Inside the first or last character, so a drag can keep it fixed.
        let anchor: CGPoint
    }

    let rectangles: [CGRect]
    let start: End
    let end: End

    init?(_ span: ReadrPDFTextSpan, in model: ReadrPDFPageText) {
        let selected = model.entries.filter { NSIntersectionRange(span.range, $0.logical).length > 0 }
        guard !span.rectangles.isEmpty,
              let first = selected.min(by: { $0.logical.location < $1.logical.location }),
              let last = selected.max(by: { $0.logical.location < $1.logical.location }) else { return nil }

        func end(at entry: ReadrPDFPageText.Entry, leading: Bool) -> End {
            let line = selected.filter { $0.line == entry.line }.reduce(CGRect.null) { $0.union($1.glyph.bounds) }
            let runsLeft = Self.readsRightToLeft(model.entries.filter { $0.line == entry.line }.map(\.glyph.text))
            let x = runsLeft == leading ? line.maxX : line.minX
            let box = entry.glyph.bounds
            return End(caret: CGRect(x: x, y: line.minY, width: 0, height: line.height),
                       anchor: CGPoint(x: box.midX, y: box.midY))
        }
        rectangles = span.rectangles
        start = end(at: first, leading: true)
        self.end = end(at: last, leading: false)
    }

    /// A number or an English word inside a Hebrew line does not turn it.
    static func readsRightToLeft(_ texts: [String]) -> Bool {
        var right = 0
        var left = 0
        for scalar in texts.lazy.flatMap(\.unicodeScalars) where scalar.properties.isAlphabetic {
            if (0x0590...0x08FF).contains(scalar.value) || (0xFB1D...0xFEFC).contains(scalar.value) { right += 1 }
            else { left += 1 }
        }
        return right >= left
    }
}
