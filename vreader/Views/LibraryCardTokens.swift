// Library tokens on Yuedu's classic (no theme) appearance. Existing call sites and action
// contracts are kept. Values: Yuedu cba03375, DesignTokens.swift and Bookshelf/HomeView.swift.
import SwiftUI

enum LibraryCardTokens {
    static let ink = DSColor.textPrimary
    static let subText = DSColor.textSecondary
    static let chipBackground = DSColor.neutralControlFill
    static let listCardBackground = DSColor.surface
    static let listRowDivider = DSColor.separator
    static let accent = DSColor.accent
    static let coverBorder = DSColor.separator
    static let finished = DSColor.accent
    static let coverProgressTrack = Color.white.opacity(0.2)
    static let coverProgressFill = Color.white.opacity(0.9)
    static let coverFinishedBadgeFill = Color.white.opacity(0.95)
    static let progressRingTrack = DSColor.accent.opacity(0.18)
    static let shellBackground = DSColor.groupedBackground
    static let navPillBackground = Color.clear
    static let navIconTint = DSColor.accent
    static let filterChipSelectedBackground = DSColor.accent
    static let filterChipBackground = DSColor.neutralControlFill
    static let filterChipSelectedText = DSColor.textOnFixedFill
    static let filterChipText = DSColor.textPrimary
    static let searchFieldBackground = DSColor.textSecondary.opacity(0.15)
    static let seeAllAccent = DSColor.accent

    static let cardCoverCornerRadius: CGFloat = 6
    static let coverAspectRatio: CGFloat = 2.0 / 3.0
    static let cardTitleFontSize: CGFloat = 13
    static let cardAuthorFontSize: CGFloat = 11
    static let cardStackSpacing: CGFloat = 6
    static let rowCoverWidth: CGFloat = 45
    static let rowCoverHeight: CGFloat = 65
    static let rowCoverCornerRadius: CGFloat = 4
    static let rowContentSpacing: CGFloat = 12
    static let rowTitleFontSize: CGFloat = 15
    static let rowAuthorFontSize: CGFloat = 13
    static let rowChipFontSize: CGFloat = 11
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
    static let sectionHeaderFontSize: CGFloat = 20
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
    static let searchFieldHorizontalPadding: CGFloat = 10
    static let searchFieldVerticalPadding: CGFloat = 10
    static let searchFieldIconSpacing: CGFloat = 8
    static let searchFieldFontSize: CGFloat = 14
    static let shellEdgePadding: CGFloat = 16
    static let shellContentPadding: CGFloat = 20
    static let continueCardStripBottomInset: CGFloat = 5
}
