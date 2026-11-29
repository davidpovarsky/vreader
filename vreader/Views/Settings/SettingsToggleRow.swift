// Native toggle with Readr's compact label column. The caller still owns
// the binding and the original actionable accessibility identifier.

import SwiftUI

/// Readr label spacing shared with the neighboring settings rows.
enum SettingsToggleRowMetrics {
    /// Title→detail spacing — design `marginTop: 2`.
    static let titleToDetailSpacing: CGFloat = 2
    /// Detail subline line spacing — design `lineHeight: 1.35` over an
    /// 11pt font ≈ a ~4pt added leading.
    static let detailLineSpacing: CGFloat = 4
}

/// Native switch with a compact symbol and wrapping label.
struct SettingsToggleRow: View {

    private let theme: ReaderThemeV2
    private let icon: Image
    private let iconBackground: Color
    private let title: String
    private let detail: String?
    private let toggleAccessibilityIdentifier: String?
    @Binding private var isOn: Bool

    /// - Parameters:
    ///   - theme: the current sheet theme.
    ///   - icon: the SF Symbol in the compact leading column.
    ///   - iconBackground: retained constructor input for existing callers.
    ///   - title: the 15pt row title.
    ///   - detail: an optional caption under the title.
    ///   - isOn: the bound on/off state driving the native switch.
    ///   - toggleAccessibilityIdentifier: applied to the actionable native
    ///     `Toggle` so UI tests can
    ///     target the switch directly.
    init(
        theme: ReaderThemeV2,
        icon: Image,
        iconBackground: Color,
        title: String,
        detail: String? = nil,
        isOn: Binding<Bool>,
        toggleAccessibilityIdentifier: String? = nil
    ) {
        self.theme = theme
        self.icon = icon
        self.iconBackground = iconBackground
        self.title = title
        self.detail = detail
        self._isOn = isOn
        self.toggleAccessibilityIdentifier = toggleAccessibilityIdentifier
    }

    /// Shared-metric mirrors exposed so the composition test can assert
    /// the toggle row reuses `SettingsIconRow`'s symbol/title vocabulary
    /// without a render path.
    static var iconTileSizeForTesting: CGFloat { SettingsRowMetrics.iconTileSize }
    static var titleFontSizeForTesting: CGFloat { SettingsRowMetrics.titleFontSize }
    static var detailFontSizeForTesting: CGFloat { SettingsRowMetrics.detailFontSize }

    /// Flips the bound value — exposed so the binding test exercises the
    /// same mutation the native toggle performs.
    func toggleForTesting() {
        isOn.toggle()
    }

    var body: some View {
        if let toggleAccessibilityIdentifier {
            nativeToggle.accessibilityIdentifier(toggleAccessibilityIdentifier)
        } else {
            nativeToggle
        }
    }

    private var nativeToggle: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: SettingsRowMetrics.tileToTitleSpacing) {
                icon
                    .font(.system(size: SettingsRowMetrics.iconGlyphSize))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .frame(width: SettingsRowMetrics.iconTileSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: SettingsToggleRowMetrics.titleToDetailSpacing) {
                    Text(title)
                        .readrSans(SettingsRowMetrics.titleFontSize, weight: .semibold, relativeTo: .subheadline)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                    if let detail {
                        Text(detail)
                            .readrSans(SettingsRowMetrics.detailFontSize, relativeTo: .caption)
                            .foregroundStyle(ReadrPalette(theme: theme).muted)
                            .lineSpacing(SettingsToggleRowMetrics.detailLineSpacing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch)
        .tint(ReadrPalette(theme: theme).ink)
        .padding(.vertical, SettingsRowMetrics.verticalPadding)
        .frame(minHeight: 44)
    }
}
