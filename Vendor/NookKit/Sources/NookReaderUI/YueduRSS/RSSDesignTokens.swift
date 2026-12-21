// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/SharedUI: DesignTokens, InterfaceEffects, Components, SettingsRows, SoftScrollEdgeStyle.
// Only the tokens these screens use, in the classic look (no theme, no page picture).
import SwiftUI

enum DSColor {
    static var accent: Color { .accentColor }
    /// Fixed blue, as upstream: a swipe button's white label cannot follow a light accent.
    static let swipeAction = Color(uiColor: .systemBlue)
    static var textPrimary: Color { Color(uiColor: .label) }
    static var textSecondary: Color { Color(uiColor: .secondaryLabel) }
    static var surface: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    static var groupedBackground: Color { Color(uiColor: .systemGroupedBackground) }
    static let neutralControlFill = Color(uiColor: .systemGray5)
    static let textOnAccent = OnAccentTextStyle()
}

/// White on the accent, black once the accent is too light for white: below WCAG's
/// 3:1 floor for UI components, as upstream.
struct OnAccentTextStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let accent = Color.accentColor.resolve(in: environment)
        func clamped(_ value: Float) -> Double { Double(min(max(value, 0), 1)) }
        let luminance = 0.2126 * clamped(accent.linearRed) + 0.7152 * clamped(accent.linearGreen)
            + 0.0722 * clamped(accent.linearBlue)
        return (1.05 / (luminance + 0.05) < 3 ? Color.black : Color.white).resolve(in: environment)
    }
}

enum DSFont {
    static var caption: Font { .caption }
    static var footnote: Font { .footnote }
    static var subheadline: Font { .subheadline }
    static var body: Font { .body }
    static var headline: Font { .headline }
    static var title3: Font { .title3 }
    static var largeTitle: Font { .largeTitle }
    static let toolbarIcon = Font.system(size: 16)
    static func fixed(size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
}

enum DSSpacing {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

enum DSAnimation {
    static let fast = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.15)
    static let standard = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)
}

extension View {
    func interfaceSectionSurface(fill: Color = DSColor.surface) -> some View {
        listRowBackground(fill)
    }

    func interfaceCardSurface(fill: Color = DSColor.surface) -> some View {
        background(fill)
    }

    func softScrollEdges() -> some View {
        modifier(SoftScrollEdgeStyle())
    }

    func themedAppSurface() -> some View {
        scrollContentBackground(.hidden)
            .background { DSColor.groupedBackground.ignoresSafeArea() }
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

private struct SoftScrollEdgeStyle: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// `LabeledContent(title, value:)` in the page's text colours.
struct ThemedLabeledContent: View {
    let title: String
    let value: String

    init(_ title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(DSColor.textSecondary)
        } label: {
            Text(title)
                .foregroundStyle(DSColor.textPrimary)
        }
    }
}
