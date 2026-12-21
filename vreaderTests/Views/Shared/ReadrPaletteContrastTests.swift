// Purpose: Every reader sheet draws text and background from one theme. Checks
// the palette tokens, and the system colours under the scheme the sheets force.

#if canImport(UIKit)
import Testing
import SwiftUI
import UIKit
@testable import vreader

@Suite("Reader sheet contrast")
struct ReadrPaletteContrastTests {

    private typealias RGB = (r: Double, g: Double, b: Double, a: Double)

    private func rgb(_ color: UIColor) -> RGB {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
    }

    private func luminance(_ c: RGB) -> Double {
        func linear(_ v: Double) -> Double {
            v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private func contrast(_ text: UIColor, on surface: UIColor) -> Double {
        let f = rgb(text), b = rgb(surface)
        let blended: RGB = (f.r * f.a + b.r * (1 - f.a), f.g * f.a + b.g * (1 - f.a),
                            f.b * f.a + b.b * (1 - f.a), 1)
        let l1 = luminance(blended), l2 = luminance(b)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    @Test(arguments: ReaderThemeV2.allCases)
    func sheetTextIsReadableOnBothSheetSurfaces(theme: ReaderThemeV2) {
        let palette = ReadrPalette(theme: theme)
        for surface in [palette.paper, palette.elevated] {
            for text in [palette.ink, palette.muted, palette.danger] {
                #expect(contrast(UIColor(text), on: UIColor(surface)) >= 4.5)
            }
        }
        #expect(contrast(UIColor(palette.onIris), on: UIColor(palette.iris)) >= 4.5)
    }

    /// A dark app with the paper theme painted white system text on paper.
    @Test(arguments: ReaderThemeV2.allCases)
    func systemTextIsReadableUnderTheForcedScheme(theme: ReaderThemeV2) {
        #expect(theme.interfaceColorScheme == (theme.isDark ? .dark : .light))
        let style = UIUserInterfaceStyle(theme.interfaceColorScheme)
        let label = UIColor.label.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        let palette = ReadrPalette(theme: theme)
        #expect(contrast(label, on: UIColor(palette.paper)) >= 4.5)
        #expect(contrast(label, on: UIColor(palette.elevated)) >= 4.5)
    }
}
#endif
