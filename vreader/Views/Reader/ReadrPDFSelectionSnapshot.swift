// Adapted from Readr (MIT), acfa21a0, PDFReaderController selection capture.
// See docs/readr-ui/READR_NOTICE.md. VReader keeps its existing PDF anchors
// and persistence: one page-specific highlight for each selected source page.
#if canImport(UIKit)
import PDFKit
import UIKit

/// A frozen native selection and its exact per-page annotation geometry.
/// The bounded pending cache owns this copy only while an action is possible.
/// Numeric TXT offsets are never used to stand in for a PDF location.
@MainActor
struct ReadrPDFSelectionSnapshot {
    let nativeSelection: PDFSelection
    let selectedText: String
    let events: [ReaderSelectionEvent]
    private let document: PDFDocument
    private var logicalTarget: ReadrPDFTextTarget? = nil
    /// Set only when PDFKit would draw other text than the selected text.
    private(set) var paint: ReadrPDFSelectionPaint? = nil

    /// Keep the word underneath the stationary handle even on the first
    /// adjustment, before the reader has ever produced a mapped selection.
    static func prepared(from point: CGPoint, to end: CGPoint, previous: PDFSelection?, tolerance: CGFloat,
                         on page: PDFPage, in view: PDFView) async throws -> Self? {
        guard let document = view.document, page.document === document else { return nil }
        @MainActor func current() -> Bool {
            view.document === document && !document.isLocked && document.allowsCopying && page.document === document
        }
        let model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { current() })
        func ranges(_ selection: PDFSelection?) -> [NSRange] {
            guard let selection, selection.pages.count == 1, selection.pages.first === page else { return [] }
            return (0..<selection.numberOfTextRanges(on: page)).map { selection.range(at: $0, on: page) }
        }
        guard let span = await ReadrPDFPageScan().drag(model, previous: ranges(previous),
            current: ranges(view.currentSelection), point: point,
            end: end, tolerance: tolerance), current(), !Task.isCancelled,
            let selection = try await ReadrPDFPageGeometry.combine(span, on: page,
                source: model.source, isCurrent: { current() }) else { return nil }
        // The worker checked complete coverage and combine checked each live
        // fragment. Do not rebuild the drag on the main actor after suspension.
        guard current(), !Task.isCancelled, model.source.utf16.elementsEqual((page.string ?? "").utf16)
        else { throw CancellationError() }
        return captureVerified(span, selection: selection, model: model, on: page, in: view)
    }

    static func capture(from start: CGPoint, to end: CGPoint, on page: PDFPage, in view: PDFView) -> Self? {
        guard let document = view.document, !document.isLocked, document.allowsCopying,
              page.document === document else { return nil }
        let model = ReadrPDFPageGeometry.model(for: page)
        guard let span = model.selection(from: start, to: end),
              let selection = ReadrPDFPageGeometry.selection(for: span, on: page) else { return nil }
        return capture(span: span, selection: selection, on: page, in: view)
    }

    static func capture(span: ReadrPDFTextSpan, selection: PDFSelection, on page: PDFPage, in view: PDFView) -> Self? {
        let model = ReadrPDFPageGeometry.model(for: page)
        guard let live = model.selectionSpan(for: span.range), live.matches(rectangles: span.rectangles),
              live.text.utf16.elementsEqual(span.text.utf16) else { return nil }
        return captureVerified(live, selection: selection, model: model, on: page, in: view)
    }

    private static func captureVerified(_ span: ReadrPDFTextSpan, selection: PDFSelection,
                                        model: ReadrPDFPageText, on page: PDFPage, in view: PDFView) -> Self? {
        guard let document = view.document, !document.isLocked, document.allowsCopying,
              page.document === document, let copy = selection.copy() as? PDFSelection,
              copy.pages.count == 1, copy.pages.first === page,
              let first = span.rectangles.first else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        let index = document.index(for: page)
        guard index >= 0, index < document.pageCount, !bounds.isEmpty, !bounds.isInfinite,
              span.rectangles.allSatisfy({ bounds.contains($0) }),
              ReadrPDFTextSpan.samePosition(span.rectangles.reduce(.null) { $0.union($1) },
                                            copy.bounds(for: page)) else { return nil }
        let event = PDFAnnotationBridge.makeSelectionEvent(selectedText: span.text, pageIndex: index,
            viewRects: span.rectangles, pageBounds: bounds, sourceRect: view.convert(view.convert(first, from: page), to: nil))
        let target = ReadrPDFTextTarget(pageIndex: index,
            range: UTF16Range(startUTF16: span.range.location, endUTF16: NSMaxRange(span.range)),
            expectedText: span.text, pageTextSHA256: ReadrPDFSourceDigest.sha256(model.text))
        return Self(nativeSelection: copy, selectedText: span.text, events: [event], document: document,
                    logicalTarget: target, paint: ReadrPDFSelectionPaint(span, in: model))
    }

    static func capture(selection: PDFSelection, in view: PDFView) -> Self? {
        guard let document = view.document, !document.isLocked, document.allowsCopying,
              let copy = selection.copy() as? PDFSelection,
              let native = copy.string,
              !native.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !copy.pages.isEmpty,
              copy.pages.allSatisfy({ document.index(for: $0) != NSNotFound }) else { return nil }

        let text = copy.pages.count == 1 ? withLogicalBrackets(native, in: copy, on: copy.pages[0]) : native
        let lines = copy.selectionsByLine()
        let pages = copy.pages.sorted { document.index(for: $0) < document.index(for: $1) }
        var events: [ReaderSelectionEvent] = []
        var hasUnrepresentableSelectedText = false
        for page in pages {
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width.isFinite, bounds.height.isFinite,
                  bounds.width > 0, bounds.height > 0 else { return nil }
            let rects = lines.filter { $0.pages.contains(page) }
                .map { $0.bounds(for: page) }
                .filter { rect in
                    rect.origin.x.isFinite && rect.origin.y.isFinite
                        && rect.width.isFinite && rect.height.isFinite
                        && rect.width > 0 && rect.height > 0
                }
            // For a single page PDFKit has already supplied the exact selected
            // text. Do not reconstruct it from character ranges: complex-script
            // glyph and string indices can disagree, especially with niqqud.
            guard let pageText = pages.count == 1 ? text : Self.text(on: page, in: copy, document: document)
                .map({ withLogicalBrackets($0, in: copy, on: page) }) else {
                // No native ranges means this page contributes no selected text.
                // A failed round trip for actual ranges cannot be silently omitted.
                if copy.numberOfTextRanges(on: page) > 0 {
                    hasUnrepresentableSelectedText = true
                }
                continue
            }
            guard !pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            guard let firstRect = rects.first else {
                hasUnrepresentableSelectedText = true
                continue
            }
            let sourceRect = view.convert(view.convert(firstRect, from: page), to: nil)
            events.append(PDFAnnotationBridge.makeSelectionEvent(
                selectedText: pageText,
                pageIndex: document.index(for: page),
                viewRects: rects, pageBounds: bounds, sourceRect: sourceRect
            ))
        }
        guard !events.isEmpty || hasUnrepresentableSelectedText else { return nil }
        // Keep native text/actions available, but never offer a partial annotation
        // packet when a selected text-bearing page cannot be represented.
        if hasUnrepresentableSelectedText { events.removeAll() }
        return Self(nativeSelection: copy, selectedText: text, events: events, document: document)
    }

    func belongs(to candidate: PDFDocument?) -> Bool {
        candidate === document && !document.isLocked && document.allowsCopying
    }

    /// A native range, never a quote search or a TXT-style document offset.
    /// Reject a glyph/string-index mismatch instead of reading another occurrence.
    func narrationTarget(in connection: ReadrPDFViewConnection) -> ReadrPDFTextTarget? {
        guard belongs(to: connection.pdfView?.document),
              let page = nativeSelection.pages.min(by: { document.index(for: $0) < document.index(for: $1) }),
              let source = ReadrPDFPageSource.capture(pageIndex: document.index(for: page), connection: connection),
              source.livePage(in: connection) === page else { return nil }
        if let logicalTarget {
            guard logicalTarget.narrationUTF16Offset(in: source.text) != nil,
                  ReadrPDFNavigationResolver.selection(for: logicalTarget, in: connection) != nil else { return nil }
            return logicalTarget
        }
        if nativeSelection.pages.count == 1 {
            guard let reconstructed = Self.text(on: page, in: nativeSelection, document: document)
                .map({ Self.withLogicalBrackets($0, in: nativeSelection, on: page) }),
                  reconstructed.utf16.elementsEqual(selectedText.utf16) else { return nil }
        }
        let model = ReadrPDFPageGeometry.model(for: page)
        var first: ReadrPDFTextTarget?
        for index in 0..<nativeSelection.numberOfTextRanges(on: page) {
            guard let logical = model.ranges(forNative: nativeSelection.range(at: index, on: page)).first,
                  let target = source.target(for: logical),
                  target.narrationUTF16Offset(in: source.text) != nil,
                  ReadrPDFNavigationResolver.selection(for: target, in: connection) != nil else { return nil }
            if let first, first.range.startUTF16 <= target.range.startUTF16 { continue }
            first = target
        }
        return first
    }

    /// PDFKit returns printed bracket shapes in Hebrew text. Turn them only
    /// when `text` is exactly the page text of the selected ranges, and only
    /// with a page model that is already prepared: this runs on every selection.
    private static func withLogicalBrackets(_ text: String, in selection: PDFSelection, on page: PDFPage) -> String {
        guard let model = ReadrPDFPageGeometry.cached(page) else { return text }
        let source = model.source as NSString
        let ranges = (0..<selection.numberOfTextRanges(on: page)).map { selection.range(at: $0, on: page) }
        guard ranges.allSatisfy({ $0.location >= 0 && $0.length >= 0 && $0.location <= source.length
                  && $0.length <= source.length - $0.location }),
              ranges.map({ source.substring(with: $0) }).joined().utf16.elementsEqual(text.utf16),
              let corrected = model.correctedText(forNative: ranges) else { return text }
        return corrected
    }

    /// Reconstruct only this page's native text ranges. Joining line.string
    /// would invent whitespace and can repeat a cross-page line's text.
    private static func text(on page: PDFPage, in selection: PDFSelection,
                             document: PDFDocument) -> String? {
        let part = PDFSelection(document: document)
        for index in 0..<selection.numberOfTextRanges(on: page) {
            let range = selection.range(at: index, on: page)
            // PDFPage.selection(for:) raises an Objective-C exception for an
            // empty/out-of-bounds range. Check without overflowing NSMaxRange.
            guard range.location != NSNotFound, range.location >= 0, range.length > 0,
                  range.location <= page.numberOfCharacters,
                  range.length <= page.numberOfCharacters - range.location,
                  let fragment = page.selection(for: range) else { return nil }
            part.add(fragment)
        }
        return part.string
    }
}

/// One token, one captured selection, one side effect. A wrong/stale token
/// cannot consume a newer selection, and a document swap invalidates the hit.
@MainActor
struct ReadrPDFSelectionCache {
    private var entry: (token: UUID, snapshot: ReadrPDFSelectionSnapshot?)?
    var token: UUID? { entry?.token }

    mutating func store(_ snapshot: ReadrPDFSelectionSnapshot?, token: UUID = UUID()) -> UUID {
        entry = (token, snapshot)
        return token
    }

    mutating func consume(token: UUID?, document: PDFDocument?) -> ReadrPDFSelectionSnapshot? {
        guard let token, let current = entry, current.token == token else { return nil }
        entry = nil
        guard let snapshot = current.snapshot, snapshot.belongs(to: document) else { return nil }
        return snapshot
    }

    /// SwiftUI may deliver the action notification after the floating menu closes.
    /// Note and highlight consume their matching snapshot in the format host.
    mutating func didDispatch(_ action: SelectionPopoverAction, token: UUID?) {
        guard let token, entry?.token == token else { return }
        switch action {
        case .note, .highlight, .readFromHere: break
        case .copy, .define, .translate, .askAI, .read: clear()
        }
    }

    mutating func clear() { entry = nil }
}
#endif
