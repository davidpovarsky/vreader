#if canImport(PDFKit)
import Foundation
import PDFKit

/// Live PDFKit objects never cross executors. Cache only a few detailed pages
/// for navigation, and reuse plain text across successive searches.
@MainActor
enum ReadrPDFPageGeometry {
    private final class Recent {
        weak var page: PDFPage?
        let model: ReadrPDFPageText

        init(_ page: PDFPage, _ model: ReadrPDFPageText) {
            self.page = page
            self.model = model
        }
    }

    private final class TextCache {
        var pages: [Int: (source: String, text: String)] = [:]
    }

    private static var recent: [Recent] = []
    private static let texts = NSMapTable<PDFDocument, TextCache>.weakToStrongObjects()
    private static let worker = ReadrPDFPageScan()

    private struct Capture {
        let source: String
        var glyphs: [ReadrPDFGlyph] = []
        var index: String.Index
        var offset = 0

        init(_ source: String) {
            self.source = source
            index = source.startIndex
        }

        // PDFPage.characterBounds(at:) can be in a different order from
        // PDFPage.string. Require the literal selection for each grapheme.
        @MainActor
        mutating func advance(on page: PDFPage, until deadline: ContinuousClock.Instant? = nil) -> Bool {
            while index < source.endIndex {
                let character = source[index]
                index = source.index(after: index)
                let range = NSRange(location: offset, length: character.utf16.count)
                offset += range.length
                if !character.isWhitespace {
                    let text = String(character)
                    if let glyph = autoreleasepool(invoking: { () -> ReadrPDFGlyph? in
                        guard let selection = native(range, on: page),
                              selection.string?.utf16.elementsEqual(text.utf16) == true else { return nil }
                        return ReadrPDFGlyph(text: text, range: range, bounds: selection.bounds(for: page))
                    }) {
                        glyphs.append(glyph)
                    }
                }
                if let deadline, ContinuousClock.now >= deadline { return false }
            }
            return true
        }
    }

    static func model(for page: PDFPage) -> ReadrPDFPageText {
        let source = page.string ?? ""
        if let cached = recent.first(where: { $0.page === page && $0.model.source.utf16.elementsEqual(source.utf16) }) {
            return cached.model
        }
        var capture = Capture(source)
        _ = capture.advance(on: page)
        let model = ReadrPDFPageText(source: source, glyphs: capture.glyphs)
        recent = [Recent(page, model)] + recent.filter { $0.page != nil && $0.page !== page }.prefix(3)
        return model
    }

    static func text(on page: PDFPage) -> String {
        let source = page.string ?? ""
        return ReadrPDFPageText.needsOrdering(source) ? model(for: page).text : source
    }

    /// Bound each native capture slice, including within a single dense page.
    /// The caller rechecks its own generation and permission after every yield.
    static func text(in document: PDFDocument, at index: Int,
                     isCurrent: @MainActor () -> Bool) async throws -> String {
        try Task.checkCancellation()
        guard isCurrent(), !document.isLocked, document.allowsCopying || document.allowsContentAccessibility,
              index >= 0, index < document.pageCount, let page = document.page(at: index) else {
            throw CancellationError()
        }
        let source = page.string ?? ""
        guard ReadrPDFPageText.needsOrdering(source) else { return source }
        let cache = texts.object(forKey: document) ?? TextCache()
        texts.setObject(cache, forKey: document)
        if let stored = cache.pages[index], stored.source.utf16.elementsEqual(source.utf16) { return stored.text }

        var capture = Capture(source)
        while !capture.advance(on: page, until: .now.advanced(by: .milliseconds(3))) {
            // A yield can immediately resume the same high-priority task.
            // Suspend briefly to give the UI run loop an actual turn.
            try await Task.sleep(for: .milliseconds(1))
            guard isCurrent(), !document.isLocked, page.document === document else { throw CancellationError() }
        }
        let value = await worker.assemble(source: source, glyphs: capture.glyphs)
        try Task.checkCancellation()
        guard isCurrent(), !document.isLocked, page.document === document,
              document.index(for: page) == index else { throw CancellationError() }
        cache.pages[index] = (source, value.text)
        return value.text
    }

    private static func native(_ range: NSRange, on page: PDFPage) -> PDFSelection? {
        // PDFKit can raise an Objective-C exception for empty or invalid ranges.
        guard range.location >= 0, range.length > 0, range.location < page.numberOfCharacters,
              range.length <= page.numberOfCharacters - range.location else { return nil }
        return page.selection(for: range)
    }

    static func selection(for span: ReadrPDFTextSpan, on page: PDFPage) -> PDFSelection? {
        guard let document = page.document, !document.isLocked, document.allowsCopying,
              let source = page.string as NSString?, !span.fragments.isEmpty else { return nil }
        let model = model(for: page)
        guard let live = model.span(for: span.range), live.text.utf16.elementsEqual(span.text.utf16),
              live.matches(rectangles: span.rectangles) else { return nil }
        if !model.isRepaired, let exact = native(span.range, on: page),
           exact.string?.utf16.elementsEqual(span.text.utf16) == true,
           span.matches(rectangles: exact.selectionsByLine().map({ $0.bounds(for: page) })) {
            return exact
        }

        let combined = PDFSelection(document: document)
        for fragment in live.fragments {
            guard let part = native(fragment.range, on: page),
                  part.string?.utf16.elementsEqual(source.substring(with: fragment.range).utf16) == true,
                  ReadrPDFTextSpan.samePosition(fragment.bounds, part.bounds(for: page)) else { return nil }
            combined.add(part)
        }
        let expected = span.rectangles.reduce(CGRect.null) { $0.union($1) }
        guard ReadrPDFTextSpan.samePosition(expected, combined.bounds(for: page)) else { return nil }
        return combined
    }

    #if canImport(UIKit)
    static func uniqueSelection(for quote: String, on page: PDFPage) -> PDFSelection? {
        let model = model(for: page)
        guard let range = ReadrPDFQuoteResolver.uniqueRange(of: quote, in: model.text),
              let span = model.span(for: range) else { return nil }
        return selection(for: span, on: page)
    }
    #endif
}
#endif
