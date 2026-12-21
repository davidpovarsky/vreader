// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/SharedUI/DesignSystem/DesignTokens.swift (the values of the shelf, the book info
// page and the search page), SharedUI/Components/ToolbarTitleAndIconLabel.swift and
// SharedUI/Components/BookCoverImage.swift (MediaCoverBadge).
// Classic appearance only. The names carry a Shelf prefix so that no other ported page's
// tokens can collide with them.
import SwiftUI

enum ShelfLayout {
    // The grid.
    static let coverCornerRadius: CGFloat = 6
    static let compactColumnCount = 3
    /// Upstream leaves the count to a setting the host lacks; a regular window starts at four.
    static let regularColumnCount = 4
    static let folderInsetRatio: CGFloat = 0.08
    static let folderSpacingRatio: CGFloat = 0.05
    static let folderCoverRadiusRatio: CGFloat = 0.5
    static let unselectedCoverOpacity: Double = 0.6
    static let selectedCoverMaximumScale: CGFloat = 1.11
    static let selectedCoverHeightGrowth: CGFloat = 12
    static let selectionMarkSize: CGFloat = 20
    static let selectionMarkLineWidth: CGFloat = 1.5
    static let selectionCheckmarkSize: CGFloat = 9
    static let selectionMarkShadowRadius: CGFloat = 1.5
    /// Upstream's 104 fits four Chinese characters; the English and Hebrew titles are longer.
    static let addToGroupLabelWidth: CGFloat = 164
    static let readableNarrowWidth: CGFloat = 480
    static let readableCompactWidth: CGFloat = 640
    static let readableExpandedWidth: CGFloat = 900

    // Book info's hero.
    static let heroWidth: CGFloat = 176
    static let heroHeight: CGFloat = 264
    static let heroBackdropBlur: CGFloat = 44
    static let heroBackdropOpacity: Double = 0.55
    static let heroBackdropSaturation: Double = 1.5
    static let heroShadowRadius: CGFloat = 18
    static let heroShadowOffsetY: CGFloat = 10

    // The search page's lists.
    static let searchListHorizontalInset: CGFloat = 29
    static let searchListCoverWidth: CGFloat = 48
    static let searchListCoverHeight: CGFloat = 72
    static let searchListCoverTextSpacing: CGFloat = 14
    static let searchProgressRingSize: CGFloat = 24
    static let searchProgressRingLineWidth: CGFloat = 2.5
    static let searchProgressRingGlyphSize: CGFloat = 8
}

enum ShelfColor {
    static let heroShadow = Color.black.opacity(0.3)
    static let selectionMarkForeground = Color.white
    static let selectionMarkFill = Color.black
    static let selectionMarkShadow = Color.black.opacity(0.35)
    static let newBadge = Color(red: 0.03, green: 0.31, blue: 0.58)
}

enum ShelfFont {
    static var serifSectionTitle: Font { .system(.title2, design: .serif, weight: .bold) }
    static var unavailableDescription: Font { .title3 }
}

/// The library pages' own words: `Resources/YueduLibrary.xcstrings`.
func shelfLocalized(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "YueduLibrary")
}

/// An icon and a title side by side in a bottom bar, where the system would drop the title.
struct ShelfToolbarLabel: View {
    let title: String
    let systemImage: String
    let width: CGFloat

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(width: width)
    }
}

/// The small disc on a cover that says it is not a plain book. Upstream marks audio and
/// video; the host marks PDFs, its one fixed-page format.
struct ShelfMediaCoverBadge: View {
    let systemImage: String
    var glyphSize: CGFloat = 9

    var body: some View {
        Image(systemName: systemImage)
            .font(DSFont.fixed(size: glyphSize, weight: .bold))
            .foregroundStyle(DSColor.textOnFixedFill)
            .padding(glyphSize * 0.5)
            .background(DSColor.accent, in: Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 0.5))
            .padding(2)
            .accessibilityHidden(true)
    }

    static func symbol(for book: LibraryBookItem) -> String? {
        book.format.lowercased() == "pdf" ? "doc.text.fill" : nil
    }
}
