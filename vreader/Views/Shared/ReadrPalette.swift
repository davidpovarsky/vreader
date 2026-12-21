// Appearance adapter only: keeps VReader's five persisted themes and engines.
import SwiftUI

struct ReadrPalette {
    let theme: ReaderThemeV2

    private var dark: Bool { theme.isDark }

    var canvas: Color {
        switch theme {
        case .paper: return ReadrDesign.color(0xEFEBE1)
        case .sepia: return ReadrDesign.color(0xE4D8BD)
        case .dark: return ReadrDesign.color(0x131109)
        case .oled: return .black
        case .photo: return Color(theme.backgroundColor)
        }
    }

    var paper: Color {
        switch theme {
        case .paper: return ReadrDesign.color(0xFAF7F0)
        case .sepia: return ReadrDesign.color(0xF3E9D0)
        case .dark: return ReadrDesign.color(0x1E1B14)
        case .oled: return ReadrDesign.color(0x080808)
        case .photo: return ReadrDesign.color(0x211D17)
        }
    }

    var elevated: Color {
        switch theme {
        case .paper: return .white
        case .sepia: return ReadrDesign.color(0xFAF2DD)
        case .dark: return ReadrDesign.color(0x282419)
        case .oled: return ReadrDesign.color(0x161616)
        case .photo: return ReadrDesign.color(0x2D2720)
        }
    }

    var ink: Color {
        switch theme {
        case .paper: return ReadrDesign.color(0x26221C)
        case .sepia: return ReadrDesign.color(0x3B3020)
        case .dark: return ReadrDesign.color(0xE7E0D1)
        case .oled, .photo: return Color(theme.inkColor)
        }
    }

    var muted: Color { ink.opacity(dark ? 0.75 : 0.73) }
    var faint: Color { muted }
    var line: Color { ink.opacity(dark ? 0.15 : 0.14) }
    /// Inactive controls retain a visible rail on the Readr paper surfaces.
    /// Sepia sets the light-family alpha: 34% clears the 1.8:1 minimum
    /// with a 1.90:1 result. The persisted reader theme tokens stay unchanged.
    var controlTrack: Color { dark ? Color.white.opacity(0.16) : ink.opacity(0.34) }
    var iris: Color { ReadrDesign.color(dark ? 0x938EE9 : 0x5B57C7) }
    var onIris: Color { dark ? canvas : .white }
    var danger: Color { ReadrDesign.color(dark ? 0xE88F8F : 0xB23D37) }
}

extension ReaderThemeV2 {
    /// Appearance that system controls and semantic colours must use on this
    /// theme's surfaces, whatever the app appearance is.
    var interfaceColorScheme: ColorScheme { isDark ? .dark : .light }
}

extension View {
    /// Resolves a whole reader surface in one scheme. The background comes from
    /// the reader theme, so unstyled text, placeholders, spinners and system
    /// empty states must not follow the app appearance instead.
    func readrReaderScheme(_ theme: ReaderThemeV2) -> some View {
        foregroundStyle(ReadrPalette(theme: theme).ink)
            .environment(\.colorScheme, theme.interfaceColorScheme)
    }
}
