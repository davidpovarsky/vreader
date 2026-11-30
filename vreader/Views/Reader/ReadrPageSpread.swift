// Facing-page geometry follows pinned Readr PagedChapterView: a one-point
// spine, zero stack spacing and a 33-em measure. Existing single-page TextKit
// insets remain unchanged. Layout and paginator call the same geometry.
import Foundation

enum ReadrPageSpread {
    static let minimumFacingWidth: CGFloat = 700
    static let spineWidth: CGFloat = 1

    nonisolated static func columns(requested: Bool, layout: EPUBLayoutPreference?, width: CGFloat) -> Int {
        requested && layout == .paged && width >= minimumFacingWidth ? 2 : 1
    }

    nonisolated static func indices(containing page: Int, total: Int, columns: Int) -> [Int] {
        guard total > 0 else { return [] }
        let count = columns == 2 ? 2 : 1
        let clamped = min(max(page, 0), total - 1)
        let start = (clamped / count) * count
        return Array(start..<min(start + count, total))
    }

    nonisolated static func visualSlots(indices: [Int], columns: Int, isRTL: Bool) -> [Int?] {
        var slots: [Int?] = indices.map { $0 }
        while slots.count < (columns == 2 ? 2 : 1) { slots.append(nil) }
        return isRTL ? Array(slots.reversed()) : slots
    }

    nonisolated static func horizontalInset(columns: Int) -> CGFloat { columns == 2 ? 56 : 16 }
    nonisolated static func topInset(columns: Int) -> CGFloat { columns == 2 ? 44 : 16 }
    nonisolated static func bottomInset(columns: Int) -> CGFloat { columns == 2 ? 40 : 16 }

    nonisolated static func blockWidth(available: CGFloat, columns: Int, fontSize: CGFloat) -> CGFloat {
        guard columns == 2 else { return available }
        let measure = fontSize * 33 + 2 * horizontalInset(columns: columns)
        return min(available, measure * 2)
    }

    nonisolated static func textWidth(available: CGFloat, columns: Int, fontSize: CGFloat) -> CGFloat {
        let block = blockWidth(available: available, columns: columns, fontSize: fontSize)
        let spine = columns == 2 ? spineWidth : 0
        return max((block - spine) / CGFloat(columns == 2 ? 2 : 1)
                   - 2 * horizontalInset(columns: columns), 1)
    }
}
