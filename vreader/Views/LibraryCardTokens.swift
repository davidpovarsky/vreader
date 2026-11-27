// Marginalia library tokens. Existing call sites and action contracts are kept.
// Reference: docs/readr-ui/DESIGN_CATALOG.md (Readr acfa21a).
import SwiftUI

enum LibraryCardTokens {
    static let ink = ReadrDesign.ink
    static let subText = ReadrDesign.muted
    static let chipBackground = ReadrDesign.ink.opacity(0.06)
    static let listCardBackground = ReadrDesign.paper
    static let listRowDivider = ReadrDesign.line
    static let accent = ReadrDesign.ink
    static let coverBorder = ReadrDesign.line
    static let finished = ReadrDesign.sage
    static let coverProgressTrack = Color.white.opacity(0.2)
    static let coverProgressFill = Color.white.opacity(0.9)
    static let coverFinishedBadgeFill = Color.white.opacity(0.95)
    static let progressRingTrack = ReadrDesign.ink.opacity(0.12)
    static let shellBackground = ReadrDesign.canvas
    static let navPillBackground = Color.clear
    static let navIconTint = ReadrDesign.ink
    static let filterChipSelectedBackground = ReadrDesign.ink
    static let filterChipBackground = Color.clear
    static let filterChipSelectedText = ReadrDesign.paper
    static let filterChipText = ReadrDesign.muted
    static let searchFieldBackground = ReadrDesign.paper
    static let seeAllAccent = ReadrDesign.muted

    static let cardCoverCornerRadius: CGFloat = 6
    static let coverAspectRatio: CGFloat = 2.0 / 3.0
    static let cardTitleFontSize: CGFloat = 13
    static let cardAuthorFontSize: CGFloat = 11
    static let cardStackSpacing: CGFloat = 8
    static let rowCoverWidth: CGFloat = 44
    static let rowCoverHeight: CGFloat = 66
    static let rowCoverCornerRadius: CGFloat = 4
    static let rowContentSpacing: CGFloat = 16
    static let rowTitleFontSize: CGFloat = 15
    static let rowAuthorFontSize: CGFloat = 12
    static let rowChipFontSize: CGFloat = 10
    static let listCardCornerRadius: CGFloat = 12
    static let coverProgressStripHeight: CGFloat = 2.5
    static let coverProgressStripInset: CGFloat = 6
    static let coverProgressStripBottomInset: CGFloat = 4
    static let coverProgressStripCornerRadius: CGFloat = 2
    static let finishedBadgeSize: CGFloat = 18
    static let finishedBadgeInset: CGFloat = 6
    static let progressRingSize: CGFloat = 30
    static let progressRingInset: CGFloat = 3
    static let progressRingLineWidth: CGFloat = 2

    static let navPillSize: CGFloat = 44
    static let navPillCornerRadius: CGFloat = 8
    static let navIconSize: CGFloat = 17
    static let navPillSpacing: CGFloat = 4
    static let titleFontSize: CGFloat = 24
    static let sectionHeaderFontSize: CGFloat = 17
    static let subtitleFontSize: CGFloat = 12
    static let filterChipCornerRadius: CGFloat = 8
    static let filterChipFontSize: CGFloat = 13
    static let filterChipHorizontalPadding: CGFloat = 14
    static let filterChipVerticalPadding: CGFloat = 8
    static let filterChipSpacing: CGFloat = 6
    static let continueCardCoverWidth: CGFloat = 150
    static let continueCardCoverHeight: CGFloat = 225
    static let continueCardCoverCornerRadius: CGFloat = 6
    static let continueCardTitleFontSize: CGFloat = 13
    static let continueCardMetaFontSize: CGFloat = 11
    static let continueCardStackSpacing: CGFloat = 10
    static let continueRailSpacing: CGFloat = 24
    static let searchFieldCornerRadius: CGFloat = 8
    static let searchFieldHorizontalPadding: CGFloat = 14
    static let searchFieldVerticalPadding: CGFloat = 10
    static let searchFieldIconSpacing: CGFloat = 8
    static let searchFieldFontSize: CGFloat = 14
    static let shellEdgePadding: CGFloat = 20
    static let shellContentPadding: CGFloat = 20
    static let continueCardStripBottomInset: CGFloat = 5

    static func serifTitleFont(size: CGFloat) -> Font {
        // Font-valued compatibility seam. Visible titles use readrLibraryTitle
        // so their size follows the actual Dynamic Type environment.
        .system(size: size, design: .serif)
    }
}
