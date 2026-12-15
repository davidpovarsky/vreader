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

    static func capture(selection: PDFSelection, in view: PDFView) -> Self? {
        guard let document = view.document, !document.isLocked, document.allowsCopying,
              let copy = selection.copy() as? PDFSelection,
              let text = copy.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !copy.pages.isEmpty,
              copy.pages.allSatisfy({ document.index(for: $0) != NSNotFound }) else { return nil }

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
            guard let pageText = pages.count == 1 ? text : Self.text(on: page, in: copy, document: document) else {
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
        if nativeSelection.pages.count == 1 {
            guard let reconstructed = Self.text(on: page, in: nativeSelection, document: document),
                  reconstructed.utf16.elementsEqual(selectedText.utf16) else { return nil }
        }
        var first: ReadrPDFTextTarget?
        for index in 0..<nativeSelection.numberOfTextRanges(on: page) {
            guard let target = source.target(for: nativeSelection.range(at: index, on: page)),
                  target.narrationUTF16Offset(in: source.text) != nil,
                  ReadrPDFNavigationResolver.selection(for: target, in: connection) != nil else { return nil }
            if let first, first.range.startUTF16 <= target.range.startUTF16 { continue }
            first = target
        }
        return first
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
