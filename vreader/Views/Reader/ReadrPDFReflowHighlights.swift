#if canImport(UIKit)
import Foundation
import PDFKit
import Observation

/// The unchanged PDF anchors are projected to page-local text ranges only when
/// PDFKit proves their geometry and exact quote. Unmappable records stay saved
/// and available on Original pages and in the annotations panel.
struct ReadrPDFReflowHighlights {
    var painted: [PaintedHighlight] = []
    var lookup: [PersistedHighlightLookupEntry] = []
    var unmappedCount = 0

    @MainActor
    static func project(_ records: [HighlightRecord], source: ReadrPDFPageSource,
                        connection: ReadrPDFViewConnection) -> Self {
        guard let page = source.livePage(in: connection), let document = page.document else { return Self() }
        var result = Self()
        for record in records where record.locator.page == source.pageIndex {
            let ranges: [NSRange]
            if let anchor = record.anchor {
                guard case .pdf(let index, let normalized) = anchor, index == source.pageIndex else {
                    result.unmappedCount += 1
                    continue
                }
                let selection = PDFSelection(document: document)
                let rects = PDFAnnotationBridge.denormalizeRects(normalized, pageBounds: page.bounds(for: .mediaBox))
                for rect in rects where !rect.isEmpty {
                    if let fragment = page.selection(for: rect) { selection.add(fragment) }
                }
                guard let text = selection.string, text.utf16.elementsEqual(record.selectedText.utf16) else {
                    result.unmappedCount += 1
                    continue
                }
                ranges = (0..<selection.numberOfTextRanges(on: page)).map { selection.range(at: $0, on: page) }
            } else if let range = ReadrPDFQuoteResolver.uniqueRange(of: record.selectedText, in: source.text,
                before: record.locator.textContextBefore, after: record.locator.textContextAfter) {
                ranges = [range]
            } else {
                result.unmappedCount += 1
                continue
            }
            let valid = ranges.filter { source.target(for: $0) != nil }
            guard valid.count == ranges.count, !valid.isEmpty else { result.unmappedCount += 1; continue }
            for range in valid {
                result.painted.append(PaintedHighlight(range: range, colorName: record.color))
                if connection.capabilities.canCreateAnnotations {
                    result.lookup.append(PersistedHighlightLookupEntry(id: record.highlightId,
                        range: range, hasNote: record.note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false))
                }
            }
        }
        return result
    }
}

/// Both presentations observe the same coordinator mutations. Persistence and
/// the original PDF renderer retain their existing implementations and IDs.
@MainActor
@Observable
final class ReadrPDFAnnotationMirror {
    var records: [HighlightRecord] = []
}

@MainActor
final class ReadrPDFMirroredHighlightRenderer: HighlightRenderer {
    private let native: PDFHighlightRenderer
    private let mirror: ReadrPDFAnnotationMirror
    init(native: PDFHighlightRenderer, mirror: ReadrPDFAnnotationMirror) {
        self.native = native
        self.mirror = mirror
    }
    func apply(record: HighlightRecord) {
        native.apply(record: record)
        mirror.records.removeAll { $0.highlightId == record.highlightId }
        mirror.records.append(record)
    }
    func remove(id: UUID) {
        native.remove(id: id)
        mirror.records.removeAll { $0.highlightId == id }
    }
    func restore(records: [HighlightRecord], forHref href: String?, using evaluator: ((String) -> Void)?) {
        native.restore(records: records, forHref: href, using: evaluator)
        mirror.records = records
    }
    func refreshNoteMetadata(records: [HighlightRecord]) {
        native.refreshNoteMetadata(records: records)
        mirror.records = records
    }
}
#endif
