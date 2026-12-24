// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/SharedUI/DesignSystem/DesignTokens.swift and InterfaceEffects.swift (the values and
// the glass of the reader's bars), Features/Reader/ReaderChromeCustomization.swift
// (ReaderChromePalette) and Features/Reader/ReaderBookmarkRibbon.swift.
// Host changes: colours come from the host's reading themes. Imported icons and custom colours
// have no store here.
#if canImport(UIKit)
import SwiftUI

/// Texts of the Yuedu reading interface, in their own table.
func yueduReaderText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "YueduReader")
}

extension DSLayout {
    static let readerModernToolGlyphHeight: CGFloat = 24
    static let readerModernBarRowHeight: CGFloat = 60
    static let readerModernTitleMinWidth: CGFloat = 160
    static let readerModernCoverButtonSize: CGFloat = 34
    static let readerModernBookCardMaxWidth: CGFloat = 480
    static let readerModernBookCardCoverWidth: CGFloat = 72
    static let readerModernBookCardCoverHeight: CGFloat = 96
    static let readerModernBookCardActionHeight: CGFloat = 66
    static let readerModernBookCardActionGlyphSize: CGFloat = 26
    static let readerModernBookCardActionColumns = 4
    static let readerQuickPanelControlHeight: CGFloat = 54
    static let readerQuickPanelTopControlHeight: CGFloat = 46
    static let readerQuickPanelTopMenuWidth: CGFloat = 120
    static let readerQuickPanelBackgroundTileWidth: CGFloat = 74
    static let readerQuickPanelReadingBackgroundTileHeight: CGFloat = 82
    static let readerQuickPanelSheetHeight: CGFloat = 420
    static let readerReadableWidth: CGFloat = 640
    /// Host: the end of a scrolling text rises clear of both capsules, their gap and margin.
    static let readerModernBarReserve: CGFloat = readerModernBarRowHeight * 2 + DSSpacing.sm + DSSpacing.xs
}

extension DSColor {
    static let neutralControlPressedFill = Color(uiColor: .systemGray3)
}

extension DSAnimation {
    static let readerFast = Animation.easeOut(duration: 0.15)
}

struct YueduReaderPalette {
    let topIcon: Color
    let bottomIcon: Color
    let bottomAccent: Color
    let panelText: Color
    /// A PDF's page stays white under a dark theme, where clear glass turns grey and the light
    /// icons on it can hardly be seen. On a dark page the tint makes no difference.
    let barGlass: Glass

    init(theme: ReaderThemeV2) {
        topIcon = Color(theme.inkColor)
        bottomIcon = Color(theme.inkColor)
        bottomAccent = Color(theme.accentColor)
        panelText = Color(theme.inkColor)
        barGlass = theme.isDark ? .regular.tint(Color(theme.backgroundColor).opacity(0.75)) : .regular
    }
}

/// An orange ribbon at the top of a bookmarked page.
struct YueduBookmarkRibbon: View {
    let isBookmarked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let width: CGFloat = 16
    static let length: CGFloat = 60
    static let trailingInset: CGFloat = 32

    private struct Strip: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 6))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }

    var body: some View {
        Strip()
            .fill(Color.orange)
            .frame(width: Self.width, height: Self.length)
            .offset(y: isBookmarked ? 0 : -Self.length)
            .frame(width: Self.width, height: Self.length)
            .clipped()
            .opacity(isBookmarked ? 1 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.32), value: isBookmarked)
            .padding(.trailing, Self.trailingInset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
#endif
