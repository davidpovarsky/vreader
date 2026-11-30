#if canImport(UIKit)
import Foundation

/// Filtering changes presentation only; native destinations and persisted
/// bookmark locators retain their original identity and coordinates.
struct ReadrPDFContentsProjection {
    let items: [ReadrPDFOutlineItem]
    let currentPage: Int?
    let query: String

    var visible: [ReadrPDFOutlineItem] { items.filter { TOCTitleFilter.matches($0.title, query: query) } }
    var current: ReadrPDFOutlineItem? {
        guard let currentPage else { return nil }
        return items.last { ($0.pageIndex ?? Int.max) <= currentPage }
    }
    var pinnedCurrent: ReadrPDFOutlineItem? {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let current, !visible.contains(where: { $0.id == current.id }) else { return nil }
        return current
    }

    static func orderedBookmarks(_ bookmarks: [BookmarkRecord]) -> [BookmarkRecord] {
        bookmarks.sorted {
            let first = $0.locator.page ?? Int.max
            let second = $1.locator.page ?? Int.max
            if first != second { return first < second }
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.bookmarkId.uuidString < $1.bookmarkId.uuidString
        }
    }
}
#endif
