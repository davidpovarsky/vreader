// Readr AppearancePopover's serif A/A stepper and paper-dot theme picker.
// The bindings remain VReader's typography/theme settings, including all five
// existing themes and its original font-size limits.
import SwiftUI

struct ReadrAppearanceControls: View {
    @Binding var fontSize: CGFloat
    @Binding var theme: ReaderThemeV2
    var allowsFontAdjustment = true

    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                if allowsFontAdjustment {
                    fontStepper
                    Spacer(minLength: 0)
                }
                themeDots
            }
            VStack(alignment: .leading, spacing: 10) {
                if allowsFontAdjustment { fontStepper }
                themeDots
            }
        }
    }

    private var fontStepper: some View {
        HStack(spacing: 0) {
            stepButton(delta: -1, size: 11, label: "Smaller text")
            palette.line.frame(width: 1, height: 30)
            stepButton(delta: 1, size: 15, label: "Larger text")
        }
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(palette.line, lineWidth: 1))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func stepButton(delta: CGFloat, size: CGFloat, label: LocalizedStringKey) -> some View {
        Button {
            fontSize = min(TypographySettings.fontSizeRange.upperBound,
                           max(TypographySettings.fontSizeRange.lowerBound, fontSize + delta))
        } label: {
            Text("A")
                .readrSerif(size, relativeTo: .body)
                .foregroundStyle(palette.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(delta < 0 ? fontSize <= TypographySettings.fontSizeRange.lowerBound
                          : fontSize >= TypographySettings.fontSizeRange.upperBound)
        .accessibilityLabel(Text(label))
        .accessibilityValue(String(format: "%.0f", fontSize))
        .accessibilityIdentifier(delta < 0 ? "readrFontSmaller" : "readrFontLarger")
    }

    private var themeDots: some View {
        HStack(spacing: 0) {
            ForEach(ReaderSettingsPanel.themePickerThemes, id: \.self) { option in
                Button { theme = option } label: {
                    ZStack {
                        Circle()
                            .fill(Color(option.backgroundColor))
                            .overlay(Circle().strokeBorder(palette.line, lineWidth: 1))
                            .frame(width: 18, height: 18)
                        if option.usesBackgroundImage {
                            Image(systemName: "photo")
                                .font(.system(size: 9))
                                .foregroundStyle(Color(option.inkColor))
                        }
                        if option == theme {
                            Circle().strokeBorder(palette.ink, lineWidth: 1.5)
                                .frame(width: 24, height: 24)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(ReaderSettingsPanel.themeDisplayName(option)) theme"))
                .accessibilityAddTraits(option == theme ? [.isSelected] : [])
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}
