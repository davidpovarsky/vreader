// Readr's compact help-row structure, adapted to VReader settings links.
// Reference: Readr/App/Settings/ProviderSettingsView.swift::helpRow.
// The public row API and destructive semantics remain unchanged.

import SwiftUI

/// Non-generic color constants for `SettingsIconRow`. Kept off the
/// generic `SettingsIconRow` type so callers and tests reference the
/// danger color without binding the `Trailing` parameter.
enum SettingsRowColors {
    /// The design's danger color for a destructive row's title (`#c44`).
    static let destructiveTitle = Color(
        .sRGB, red: 0xc4 / 255.0, green: 0x44 / 255.0, blue: 0x44 / 255.0
    )
}

/// Metrics used by the actual SettingsIconRow and SettingsToggleRow builders.
/// Readr uses an unboxed 13pt symbol in an 18pt column and 10pt separation.
/// The historical "tile" names stay source-compatible; no tile is drawn.
enum SettingsRowMetrics {
    static let iconTileSize: CGFloat = 18
    static let iconGlyphSize: CGFloat = 13
    static let tileToTitleSpacing: CGFloat = 10
    static let verticalPadding: CGFloat = 0
    static let titleToDetailSpacing: CGFloat = 2
    static let trailingValueGap: CGFloat = 4
    static let titleFontSize: CGFloat = 15
    static let detailFontSize: CGFloat = 12
    static let trailingValueFontSize: CGFloat = 12
    static let chevronSize: CGFloat = 11
}

/// A compact Readr settings row with VReader's existing trailing slots.
struct SettingsIconRow<Trailing: View>: View {

    private let theme: ReaderThemeV2
    private let icon: Image
    private let iconBackground: Color
    private let title: String
    private let detail: String?
    private let trailingValue: String?
    private let showsChevron: Bool
    private let isDestructive: Bool
    private let trailing: Trailing

    /// Designated init.
    /// - Parameters:
    ///   - theme: the sheet theme (Settings is always `.paper`, but the
    ///     row is theme-input for future-proofing).
    ///   - icon: the SF Symbol in the compact leading column.
    ///   - iconBackground: retained constructor input for existing callers.
    ///   - title: the 15pt row title.
    ///   - detail: an optional 11pt subline under the title.
    ///   - trailingValue: an optional value string before the chevron.
    ///   - showsChevron: whether the disclosure chevron is drawn.
    ///   - isDestructive: renders the title in the danger color.
    ///   - trailing: an arbitrary trailing view (e.g. a `Toggle`).
    init(
        theme: ReaderThemeV2,
        icon: Image,
        iconBackground: Color,
        title: String,
        detail: String? = nil,
        trailingValue: String? = nil,
        showsChevron: Bool = true,
        isDestructive: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.theme = theme
        self.icon = icon
        self.iconBackground = iconBackground
        self.title = title
        self.detail = detail
        self.trailingValue = trailingValue
        self.showsChevron = showsChevron
        self.isDestructive = isDestructive
        self.trailing = trailing()
    }

    /// The title color the row will render — danger red when
    /// destructive, otherwise the theme ink. Exposed for the
    /// composition test (the `ReaderSettingsPanel` `*ForTesting`
    /// precedent).
    var resolvedTitleColorForTesting: Color {
        isDestructive ? SettingsRowColors.destructiveTitle : ReadrPalette(theme: theme).ink
    }

    var body: some View {
        HStack(spacing: SettingsRowMetrics.tileToTitleSpacing) {
            iconTile
            VStack(alignment: .leading, spacing: SettingsRowMetrics.titleToDetailSpacing) {
                Text(title)
                    .readrSans(SettingsRowMetrics.titleFontSize, weight: .semibold, relativeTo: .subheadline)
                    .foregroundStyle(resolvedTitleColorForTesting)
                if let detail {
                    Text(detail)
                        .readrSans(SettingsRowMetrics.detailFontSize, relativeTo: .caption)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            trailing
            if let trailingValue {
                Text(trailingValue)
                    .readrSans(SettingsRowMetrics.trailingValueFontSize)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    // Design `Row`: `marginRight: 4` between the value
                    // and the chevron.
                    .padding(.trailing, showsChevron ? SettingsRowMetrics.trailingValueGap : 0)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: SettingsRowMetrics.chevronSize, weight: .semibold))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
        }
        .padding(.vertical, SettingsRowMetrics.verticalPadding)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var iconTile: some View {
        icon
            .font(.system(size: SettingsRowMetrics.iconGlyphSize))
            .foregroundStyle(ReadrPalette(theme: theme).muted)
            .frame(width: SettingsRowMetrics.iconTileSize)
            .accessibilityHidden(true)
    }

}

// MARK: - Convenience init (value-string-only rows)

extension SettingsIconRow where Trailing == EmptyView {

    /// Convenience init for the common row — a value string + chevron,
    /// no custom trailing view.
    init(
        theme: ReaderThemeV2,
        icon: Image,
        iconBackground: Color,
        title: String,
        detail: String? = nil,
        trailingValue: String? = nil,
        showsChevron: Bool = true,
        isDestructive: Bool = false
    ) {
        self.init(
            theme: theme,
            icon: icon,
            iconBackground: iconBackground,
            title: title,
            detail: detail,
            trailingValue: trailingValue,
            showsChevron: showsChevron,
            isDestructive: isDestructive,
            trailing: { EmptyView() }
        )
    }
}
