#if canImport(UIKit)
import Foundation
import PDFKit

/// All exact PDF navigation uses the live view. Search paint has its own
/// lifetime and never replaces the user's currentSelection or selection handles.
@MainActor
final class ReadrPDFNativeNavigation {
    private weak var paintedView: PDFView?
    private var paint: PDFSelection?
    private var clearTask: Task<Void, Never>?

    @discardableResult
    func navigate(to target: ReadrPDFTextTarget, connection: ReadrPDFViewConnection) -> Bool {
        guard let selection = ReadrPDFNavigationResolver.selection(for: target, in: connection),
              let view = connection.pdfView, let page = selection.pages.first else { return false }
        clear()
        // In a continuous, fit-width view PDFKit's selection jump can align
        // the glyphs with the top of the viewport, making the following page
        // current even though the resolved range belongs to this page.
        // Establish the source page first; scroll only if its exact glyphs
        // still need revealing. Never substitute an artificial page indicator.
        Self.reveal(selection.bounds(for: page), on: page, in: view)
        guard let paint = ReadrPDFSearchPaint.show(selection, in: view) else { return false }
        self.paint = paint
        paintedView = view
        clearTask = Task { @MainActor [weak self, weak view] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard let self, self.paint === paint else { return }
            if let view { ReadrPDFSearchPaint.clear(paint, from: view) }
            self.paint = nil
            self.paintedView = nil
        }
        return true
    }

    @discardableResult
    func navigate(to target: ReadrPDFDestinationTarget, connection: ReadrPDFViewConnection) -> Bool {
        guard let destination = ReadrPDFNavigationResolver.destination(for: target, in: connection),
              let view = connection.pdfView else { return false }
        clear()
        // A PDF outline's zero zoom explicitly means retain the current scale.
        if target.zoom == 0 { destination.zoom = view.scaleFactor }
        if target.zoom > 0 { view.autoScales = false }
        view.scaleFactor = destination.zoom
        view.go(to: destination)
        return true
    }

    static func reveal(_ rect: CGRect, on page: PDFPage, in view: PDFView) {
        if view.currentPage !== page {
            view.go(to: page)
            view.layoutIfNeeded()
        }
        guard !rect.isNull, !rect.isEmpty,
              rect.minX.isFinite, rect.minY.isFinite,
              rect.maxX.isFinite, rect.maxY.isFinite else { return }
        let visible = view.bounds.insetBy(dx: -1, dy: -1)
        let converted = view.convert(rect, from: page)
        guard !visible.contains(converted) else { return }
        // Keep the native zoom and use PDFKit's rectangle-reveal API rather
        // than forcing the start of the match to the viewport's leading edge.
        view.go(to: rect, on: page)
        view.layoutIfNeeded()
    }
    func clear() {
        clearTask?.cancel()
        clearTask = nil
        if let paint, let paintedView { ReadrPDFSearchPaint.clear(paint, from: paintedView) }
        paint = nil
        paintedView = nil
    }
}

/// Legacy page/quote locators have no occurrence range. Resolve only one exact
/// literal match on that page, optionally disambiguated by its original context.
/// Ambiguous/missing quotes deliberately remain page-level navigation.
enum ReadrPDFQuoteResolver {
    static func uniqueRange(of quote: String, in text: String,
                            before: String? = nil, after: String? = nil) -> NSRange? {
        guard !quote.isEmpty else { return nil }
        let source = text as NSString
        var start = 0
        var only: NSRange?
        while start < source.length {
            let range = source.range(of: quote, options: .literal,
                range: NSRange(location: start, length: source.length - start))
            guard range.location != NSNotFound, range.length > 0 else { break }
            // NSString searches raw UTF-16 ranges. Advance one code unit after
            // the match start so overlapping literals are not skipped; the
            // context after the quote still starts at its actual end.
            start = range.location + 1
            if matchesContext(before, endingAt: range.location, in: source),
               matchesContext(after, startingAt: NSMaxRange(range), in: source) {
                if only != nil { return nil }
                only = range
            }
        }
        return only
    }

    private static func matchesContext(_ context: String?, endingAt end: Int, in source: NSString) -> Bool {
        guard let context, !context.isEmpty else { return true }
        let count = (context as NSString).length
        guard count <= end else { return false }
        return source.substring(with: NSRange(location: end - count, length: count)).utf16.elementsEqual(context.utf16)
    }

    private static func matchesContext(_ context: String?, startingAt start: Int, in source: NSString) -> Bool {
        guard let context, !context.isEmpty else { return true }
        let count = (context as NSString).length
        guard count <= source.length - start else { return false }
        return source.substring(with: NSRange(location: start, length: count)).utf16.elementsEqual(context.utf16)
    }
}
#endif
