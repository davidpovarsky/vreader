// Adapted from Readr acfa21a App/Views/PDF/PDFReaderController.swift.
// Readr MIT attribution: docs/readr-ui/READR_NOTICE.md.
#if canImport(UIKit)
import PDFKit

struct ReadrPDFOutlineItem: Identifiable, Sendable, Equatable {
    let id: String
    let title: String
    let depth: Int
    let destination: ReadrPDFDestinationTarget?
    var pageIndex: Int? { destination?.pageIndex }
}

@MainActor
enum ReadrPDFOutlineSnapshot {
    static func items(in connection: ReadrPDFViewConnection) -> [ReadrPDFOutlineItem] {
        guard let document = connection.pdfView?.document,
              let identity = connection.documentIdentity,
              let root = document.outlineRoot else { return [] }
        var items: [ReadrPDFOutlineItem] = []
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(root)]
        var pending: [(PDFOutline, Int, String)] = children(of: root, depth: 0, path: "")
        // Iterative traversal retains deep legitimate outlines; identity
        // detection prevents malformed cycles without a depth/result cap.
        while let (node, depth, path) = pending.popLast() {
            guard seen.insert(ObjectIdentifier(node)).inserted else { continue }
            let label = (node.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let native = (node.action as? PDFActionGoTo)?.destination ?? node.destination
            let target: ReadrPDFDestinationTarget?
            if let native, let page = native.page, page.document === document {
                let index = document.index(for: page)
                if index != NSNotFound, index >= 0, index < document.pageCount,
                   native.point.x.isFinite, native.point.y.isFinite,
                   native.zoom.isFinite, native.zoom >= 0 {
                    // PDFKit reports a missing zoom, as in every /Fit entry, as the largest finite
                    // number. Taken literally it opened the chapter at the maximum zoom.
                    let zoom = native.zoom == kPDFDestinationUnspecifiedValue ? 0 : native.zoom
                    target = ReadrPDFDestinationTarget(documentIdentity: identity, pageIndex: index,
                        point: native.point, zoom: zoom)
                } else { target = nil }
            } else { target = nil }
            items.append(ReadrPDFOutlineItem(id: path,
                title: label.isEmpty ? String(localized: "Untitled section") : label, depth: depth, destination: target))
            pending.append(contentsOf: children(of: node, depth: depth + 1, path: path))
        }
        return items
    }

    private static func children(of node: PDFOutline, depth: Int, path: String) -> [(PDFOutline, Int, String)] {
        (0..<node.numberOfChildren).reversed().compactMap { index in
            node.child(at: index).map { ($0, depth, "\(path)/\(index)") }
        }
    }
}
#endif
