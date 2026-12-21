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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ForEach(items) { item in
            Button { onSelect(item) } label: {
                HStack(spacing: 8) {
                    Text(item.title)
                        .readrSerif(13.5, relativeTo: .body)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    Spacer(minLength: 12)
                    if let page = item.pageIndex {
                        if bookmarkedPages.contains(page) {
                            Image(systemName: "bookmark.fill").font(.caption2)
                                .accessibilityHidden(true)
                        }
                        Text("\(page + 1)").font(.caption).monospacedDigit()
                            .foregroundStyle(ReadrPalette(theme: theme).muted)
                    }
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 12)
                .padding(.leading, CGFloat(item.depth) * 14)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(currentID == item.id ? ReadrPalette(theme: theme).ink.opacity(0.06) : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(item.destination == nil)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.pageIndex.map { String(localized: "Page \(String($0 + 1))") } ?? String(localized: "Section"))
            .accessibilityAddTraits(currentID == item.id ? [.isSelected] : [])
            .accessibilityHint(item.pageIndex.map { bookmarkedPages.contains($0) ? String(localized: "Has a bookmark") : "" } ?? "")
            .accessibilityIdentifier("pdfOutlineRow-\(item.id)")
            .id(item.id)
        }
    }
}

struct ReadrPDFContentsBookmarkRow: View {
    let bookmark: BookmarkRecord
    let theme: ReaderThemeV2
    let onNavigate: () -> Void
    let onRemove: () -> Void
    let onRename: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onNavigate) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(bookmark.locator.page.map { String(localized: "Page \(String($0 + 1))") } ?? String(localized: "Bookmark"))
                        .readrSans(10.5, weight: .semibold, relativeTo: .caption)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                    if let text = bookmark.title ?? bookmark.locator.textQuote, !text.isEmpty {
                        Text(text).readrSerif(13.5, relativeTo: .body).lineLimit(2)
                            .foregroundStyle(ReadrPalette(theme: theme).ink)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tocBookmarkRow-\(bookmark.bookmarkId)")
            .accessibilityAction(named: Text("Rename"), onRename)
            Button(action: onRename) {
                Image(systemName: "pencil").font(.system(size: 12))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rename bookmark")
            .accessibilityIdentifier("pdfRenameBookmark-\(bookmark.bookmarkId)")
            Button(action: onRemove) {
                Image(systemName: "xmark").font(.system(size: 11))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove bookmark")
            .accessibilityIdentifier("pdfRemoveBookmark-\(bookmark.bookmarkId)")
        }
        .padding(.leading, 12)
    }
}
#endif
