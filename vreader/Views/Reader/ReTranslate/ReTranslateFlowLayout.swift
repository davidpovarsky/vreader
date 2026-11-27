// Purpose: Feature #56 WI-15 — a minimal SwiftUI `Layout` implementation
// for wrapping a horizontal stack onto multiple rows. Used by
// `ReTranslateModelChips` (in `ReTranslatePickerSheetParts.swift`); a
// future picker section that needs the same shape can reuse it.
//
// SwiftUI does not ship a native flow layout under the minimum iOS target;
// this is the standard `Layout`-protocol implementation.
//
// Extracted from `ReTranslatePickerSheetParts.swift` so neither file
// exceeds the ~300-LoC guidance (rule 50 §9).
//
// @coordinates-with: ReTranslatePickerSheetParts.swift,
//   dev-docs/plans/20260519-feature-56-bilingual-reading.md (WI-15)

import SwiftUI

/// Minimal flow layout — wraps subviews when they exceed one row's width.
struct ReTranslateFlowLayout: Layout {
    let spacing: CGFloat
    var layoutDirection: LayoutDirection = .leftToRight

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var widestRow: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(
                width: maxWidth.isFinite ? maxWidth : nil, height: nil))
            if rowWidth + size.width > maxWidth, rowWidth > 0 {
                widestRow = max(widestRow, rowWidth - spacing)
                totalHeight += rowHeight + spacing
                rowWidth = size.width + spacing
                rowHeight = size.height
            } else {
                rowWidth += size.width + spacing
                rowHeight = max(rowHeight, size.height)
            }
        }
        widestRow = max(widestRow, max(0, rowWidth - spacing))
        return CGSize(width: maxWidth.isFinite ? maxWidth : widestRow,
                      height: totalHeight + rowHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var x: CGFloat = 0
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x + size.width > bounds.width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            let originX = layoutDirection == .rightToLeft
                ? bounds.maxX - x - size.width : bounds.minX + x
            view.place(at: CGPoint(x: originX, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
