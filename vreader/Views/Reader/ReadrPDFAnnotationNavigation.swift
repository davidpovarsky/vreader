#if canImport(UIKit)
import Foundation
import PDFKit

/// Reconstructs the saved native geometry before choosing a text destination.
/// Repeated quotes are never resolved by their first occurrence. For a multiline
/// selection, its complete saved quote must match before its first real native
/// range supplies the visible reading position; persisted paint remains intact.
@MainActor
enum ReadrPDFAnnotationNavigation {
    static func textTarget(for target: ReadrPDFAnnotationTarget, fingerprint: String,
                           connection: ReadrPDFViewConnection) -> ReadrPDFTextTarget? {
        guard target.bookFingerprintKey == fingerprint, connection.capabilities.canSelectText,
              let document = connection.pdfView?.document, !document.isLocked, document.allowsCopying,
              !target.expectedText.isEmpty,
              case .pdf(let index, let normalized) = target.anchor,
              index == target.pageIndex, !normalized.isEmpty,
              normalized.allSatisfy(validNormalizedRect),
              let source = ReadrPDFPageSource.capture(pageIndex: index, connection: connection),
              let page = source.livePage(in: connection), page.document === document,
              let ranges = ranges(on: page, normalized: normalized, quote: target.expectedText),
              let first = ranges.first, let result = source.target(for: first),
              ReadrPDFNavigationResolver.selection(for: result, in: connection) != nil else { return nil }
        return result
    }

    static func ranges(on page: PDFPage, normalized: [CGRect], quote: String) -> [NSRange]? {
        guard let document = page.document, document.allowsCopying, !document.isLocked,
              !quote.isEmpty, !normalized.isEmpty, normalized.allSatisfy(validNormalizedRect) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.origin.x.isFinite, bounds.origin.y.isFinite,
              bounds.size.width.isFinite, bounds.size.height.isFinite,
              bounds.size.width > 0, bounds.size.height > 0 else { return nil }
        let rectangles = PDFAnnotationBridge.denormalizeRects(normalized, pageBounds: bounds)
        guard rectangles.count == normalized.count,
              rectangles.allSatisfy({ !$0.isEmpty && !$0.isNull && bounds.contains($0) }) else { return nil }
        let model = ReadrPDFPageGeometry.model(for: page)
        if let span = model.span(rectangles: rectangles),
           span.text.utf16.elementsEqual(quote.utf16) {
            return [span.range]
        }
        // Legacy records saved the native selection string, including its
        // original run breaks. Verify that complete quote before mapping it.
        let selection = PDFSelection(document: document)
        for rectangle in rectangles {
            guard let fragment = page.selection(for: rectangle) else { return nil }
            selection.add(fragment)
        }
        guard selection.string?.utf16.elementsEqual(quote.utf16) == true else { return nil }
        let count = selection.numberOfTextRanges(on: page)
        guard count > 0 else { return nil }
        var result = [NSRange]()
        for index in 0..<count {
            let range = selection.range(at: index, on: page)
            guard range.location != NSNotFound, range.location >= 0, range.length > 0,
                  range.location < page.numberOfCharacters,
                  range.length <= page.numberOfCharacters - range.location else { return nil }
            let mapped = model.ranges(forNative: range)
            guard !mapped.isEmpty else { return nil }
            result.append(contentsOf: mapped)
        }
        return result.sorted { $0.location < $1.location }
    }

    private static func validNormalizedRect(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite && rect.origin.y.isFinite
            && rect.size.width.isFinite && rect.size.height.isFinite
            && rect.origin.x >= 0 && rect.origin.y >= 0
            && rect.size.width > 0 && rect.size.height > 0
            && rect.origin.x + rect.size.width <= 1
            && rect.origin.y + rect.size.height <= 1
    }
}
#endif
