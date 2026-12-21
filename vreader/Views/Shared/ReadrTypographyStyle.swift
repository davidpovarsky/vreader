// Exact Readr base sizes, scaled by the actual SwiftUI Dynamic Type environment.
// System font designs preserve language fallback without private font names.
import SwiftUI

private struct ReadrTypographyStyle: ViewModifier {
    @ScaledMetric private var pointSize: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    init(
        _ size: CGFloat, weight: Font.Weight, design: Font.Design,
        relativeTo style: Font.TextStyle
    ) {
        _pointSize = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: pointSize, weight: weight, design: design))
    }
}

extension View {
    func readrSerif(
        _ size: CGFloat, weight: Font.Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> some View {
        modifier(ReadrTypographyStyle(size, weight: weight, design: .serif, relativeTo: style))
    }

    func readrSans(
        _ size: CGFloat, weight: Font.Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> some View {
        modifier(ReadrTypographyStyle(size, weight: weight, design: .default, relativeTo: style))
    }

    /// Library titles use the system face, as Yuedu's shelf does.
    func readrLibraryTitle(_ size: CGFloat) -> some View {
        readrSans(size, relativeTo: size >= 20 ? .title2 : .body)
    }
}
