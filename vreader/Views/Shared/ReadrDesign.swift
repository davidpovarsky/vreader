// Readr's Marginalia presentation language, adapted to VReader's complete UI.
// Reference/attribution: docs/readr-ui/DESIGN_CATALOG.md and READR_NOTICE.md.
// This namespace contains appearance only; it never changes reader preferences.

import SwiftUI
import UIKit

enum ReadrDesign {
    static let canvas = adaptive(light: 0xEFEBE1, dark: 0x131109)
    static let paper = adaptive(light: 0xFAF7F0, dark: 0x1E1B14)
    static let elevated = adaptive(light: 0xFFFFFF, dark: 0x282419)
    static let ink = adaptive(light: 0x26221C, dark: 0xE7E0D1)
    // The slightly stronger secondary light ink retains legibility at small sizes.
    static let muted = adaptive(light: 0x71695D, dark: 0xADA493)
    static let faint = adaptive(light: 0x7E7669, dark: 0x9C9483)
    static let line = adaptive(light: 0x26221C, dark: 0xE7E0D1, alpha: 0.14)
    static let iris = adaptive(light: 0x5B57C7, dark: 0x938EE9)
    static let sage = adaptive(light: 0x4D6953, dark: 0x9EB49B)
    static let aiGlyph = "✦"
    static let noteGlyph = "❋"
    static let coverRadius: CGFloat = 6
    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 8
    static let minimumTarget: CGFloat = 44

    static func serif(
        _ size: CGFloat, weight: Font.Weight = .regular,
        relativeTo: Font.TextStyle = .body
    ) -> Font {
        let base = UIFont.systemFont(ofSize: size).fontDescriptor
        let name = (base.withDesign(.serif) ?? base).postscriptName
        return .custom(name, size: size, relativeTo: relativeTo).weight(weight)
    }

    static func sans(
        _ size: CGFloat, weight: Font.Weight = .regular,
        relativeTo: Font.TextStyle = .body
    ) -> Font {
        .custom(UIFont.systemFont(ofSize: size).fontName,
                size: size, relativeTo: relativeTo).weight(weight)
    }

    static func color(_ hex: UInt32, alpha: CGFloat = 1) -> Color {
        Color(uiColor: uiColor(hex, alpha: alpha))
    }

    static func uiColor(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xff) / 255,
                green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }

    private static func adaptive(
        light: UInt32, dark: UInt32, alpha: CGFloat = 1
    ) -> Color {
        Color(uiColor: UIColor { traits in
            uiColor(traits.userInterfaceStyle == .dark ? dark : light, alpha: alpha)
        })
    }
}

/// Quiet ink button used for primary non-AI actions (Import, Continue).
struct ReadrPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ReadrDesign.sans(13, weight: .semibold, relativeTo: .callout))
            .padding(.horizontal, 18)
            .frame(minHeight: ReadrDesign.minimumTarget)
            .foregroundStyle(ReadrDesign.paper)
            .background(ReadrDesign.ink, in: Capsule())
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.78 : 1)
    }
}

/// Applies the same paper treatment to system forms without replacing controls.
struct ReadrFormStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(ReadrDesign.canvas)
            .foregroundStyle(ReadrDesign.ink)
            .toolbarBackground(ReadrDesign.canvas, for: .navigationBar)
            .tint(ReadrDesign.ink)
    }
}
