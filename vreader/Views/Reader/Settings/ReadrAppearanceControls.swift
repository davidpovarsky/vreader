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
        themes
        if allowsFontAdjustment { fontStepper }
    }

    private var fontStepper: some View {
        // Not a LabeledContent: that one adds its title and the letter A to each button's label.
        HStack {
            Text("Text size")
            Spacer()
            HStack(spacing: 10) {
                stepButton(delta: -1, font: .footnote, label: "Smaller text")
                Text(fontSize, format: .number.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                    .frame(minWidth: 26)
                stepButton(delta: 1, font: .title3, label: "Larger text")
            }
        }
    }

    private func stepButton(delta: CGFloat, font: Font, label: LocalizedStringKey) -> some View {
        Button {
            fontSize = min(TypographySettings.fontSizeRange.upperBound,
                           max(TypographySettings.fontSizeRange.lowerBound, fontSize + delta))
        } label: {
            Text("A").font(font).frame(width: 28, height: 28)
        }
        .buttonStyle(.bordered)
        .disabled(delta < 0 ? fontSize <= TypographySettings.fontSizeRange.lowerBound
                          : fontSize >= TypographySettings.fontSizeRange.upperBound)
        .accessibilityLabel(Text(label))
        .accessibilityValue(String(format: "%.0f", fontSize))
        .accessibilityIdentifier(delta < 0 ? "readrFontSmaller" : "readrFontLarger")
    }

    private var themes: some View {
        HStack(spacing: 0) {
            ForEach(ReaderSettingsPanel.themePickerThemes, id: \.self) { option in
                Button { theme = option } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(Color(option.backgroundColor))
                                .overlay(Circle().strokeBorder(palette.line, lineWidth: 1))
                            if option.usesBackgroundImage {
                                Image(systemName: "photo").font(.footnote)
                            } else {
                                Text("Aa").font(.footnote)
                            }
                            if option == theme {
                                Circle().strokeBorder(palette.ink, lineWidth: 2).padding(-4)
                            }
                        }
                        .foregroundStyle(Color(option.inkColor))
                        .frame(width: 40, height: 40)
                        Text(ReaderSettingsPanel.themeDisplayName(option))
                            .font(.caption)
                            .foregroundStyle(option == theme ? palette.ink : palette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(ReaderSettingsPanel.themeDisplayName(option)) theme"))
                .accessibilityAddTraits(option == theme ? [.isSelected] : [])
            }
        }
    }
}
