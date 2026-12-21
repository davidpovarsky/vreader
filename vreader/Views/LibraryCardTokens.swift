// Library tokens on Yuedu's classic (no theme) appearance. Existing call sites and action
// contracts are kept. Values: Yuedu cba03375, DesignTokens.swift and Bookshelf/HomeView.swift.
import SwiftUI

enum LibraryCardTokens {
    static let ink = DSColor.textPrimary
    static let subText = DSColor.textSecondary
    static let chipBackground = DSColor.neutralControlFill
    static let listCardBackground = DSColor.surface
    static let accent = DSColor.accent
    static let finished = DSColor.accent
    static let progressRingTrack = DSColor.accent.opacity(0.18)
    static let shellBackground = DSColor.groupedBackground
    static let navPillBackground = Color.clear
    static let navIconTint = DSColor.accent
    static let filterChipSelectedBackground = DSColor.accent
    static let filterChipBackground = DSColor.neutralControlFill
    static let filterChipSelectedText = DSColor.textOnFixedFill
    static let searchFieldBackground = DSColor.textSecondary.opacity(0.15)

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

    static let navPillSize: CGFloat = 44
    static let navPillCornerRadius: CGFloat = 8
    static let titleFontSize: CGFloat = 24
    static let sectionHeaderFontSize: CGFloat = 20
    static let subtitleFontSize: CGFloat = 12
    static let filterChipCornerRadius: CGFloat = 8
    static let filterChipFontSize: CGFloat = 13
    static let continueCardCoverWidth: CGFloat = 150
    static let continueCardCoverHeight: CGFloat = 225
    static let continueCardTitleFontSize: CGFloat = 13
    static let searchFieldCornerRadius: CGFloat = 8
}
