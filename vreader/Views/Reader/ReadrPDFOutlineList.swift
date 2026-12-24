// Adapted from Readr acfa21a App/Views/PDF/PDFOutlineList.swift.
// MIT attribution: docs/readr-ui/READR_NOTICE.md. Native hit targets remain 44pt.
#if canImport(UIKit)
import SwiftUI

struct ReadrPDFOutlineList: View {
    let items: [ReadrPDFOutlineItem]
    let currentID: String?
    let bookmarkedPages: Set<Int>
    let theme: ReaderThemeV2
    let onSelect: (ReadrPDFOutlineItem) -> Void

    var body: some View {
        ForEach(items) { item in
            TOCContentsRow(
                theme: theme, title: item.title, level: item.depth,
                page: item.pageIndex.map { $0 + 1 }, isCurrent: currentID == item.id,
                bookmarked: item.pageIndex.map { bookmarkedPages.contains($0) } ?? false,
                onTap: { onSelect(item) })
            .disabled(item.destination == nil)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.pageIndex.map { String(localized: "Page \(String($0 + 1))") } ?? String(localized: "Section"))
            .accessibilityHint(item.pageIndex.map { bookmarkedPages.contains($0) ? String(localized: "Has a bookmark") : "" } ?? "")
            .accessibilityIdentifier("pdfOutlineRow-\(item.id)")
            .id(item.id)
        }
    }
}
#endif
