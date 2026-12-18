// Readr AppearancePopover's typeface menu, adapted to VReader's historical
// three-option binding. The existing type/testing name is retained so no
// settings or stored-value contract changes. Out-of-set values are displayed
// without coercion; the menu writes only when the user chooses an option.

import SwiftUI

/// A custom typeface-preview pill toggle mirroring the design's
/// segmented "Font" pill.
struct TypefacePillToggle: View {

    /// One pill option — a `ReaderFontFamily`, its label, and the
    /// SwiftUI `Font` used to render the label in its own typeface.
    struct Option: Equatable {
        let family: ReaderFontFamily
        let label: String
        /// The preview font for the option's label, at the pill's
        /// label point size.
        let previewFont: Font
    }

    /// The pill's option set — the current `fontFamilySection`
    /// segmented picker's three options, in its declaration order
    /// (`vreader/Views/Reader/ReaderSettingsPanel.swift`). Faithful
    /// re-skin: NOT the design's 2 options, NOT all 5
    /// `ReaderFontFamily` cases (feature #66 plan §2).
    static let options: [Option] = [
        Option(family: .system, label: "System", previewFont: .system(size: pillLabelSize)),
        Option(family: .serif, label: "Serif",
               previewFont: .system(size: pillLabelSize, design: .serif)),
        Option(family: .monospace, label: "Monospace",
               previewFont: .system(size: pillLabelSize, design: .monospaced)),
    ]

    /// The pill label point size — the design's `fontSize: 15`.
    private static let pillLabelSize: CGFloat = 15

    /// The bound font-family selection.
    @Binding var selection: ReaderFontFamily
    /// VoiceOver label for the picker (e.g. "Font family").
    let accessibilityLabel: String
    /// The active reader theme — drives track / fill / ink contrast.
    var theme: ReaderThemeV2 = .default

    init(
        selection: Binding<ReaderFontFamily>,
        accessibilityLabel: String,
        theme: ReaderThemeV2 = .default
    ) {
        self._selection = selection
        self.accessibilityLabel = accessibilityLabel
        self.theme = theme
    }

    // MARK: - Selection logic (testable)

    /// Whether `family` is the bound selection. Returns false for an
    /// out-of-set bound value (a persisted `.sourceSerif4` / `.inter`).
    func isSelected(_ family: ReaderFontFamily) -> Bool {
        selection == family
    }

    /// Selects `family` — writes it through the binding.
    func select(_ family: ReaderFontFamily) {
        if selection != family { selection = family }
    }

    // MARK: - Body

    var body: some View {
        Menu {
            Picker(accessibilityLabel, selection: $selection) {
                ForEach(Self.options, id: \.family) { option in
                    Text(LocalizedStringKey(option.label)).tag(option.family)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack {
                Text(LocalizedStringKey(selectedLabel))
                    .font(Self.options.first { $0.family == selection }?.previewFont
                          ?? .system(size: 15))
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
            .foregroundStyle(ReadrPalette(theme: theme).ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(RoundedRectangle(cornerRadius: 8)
            .strokeBorder(ReadrPalette(theme: theme).line, lineWidth: 1))
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(Text(LocalizedStringKey(selectedLabel)))
        .accessibilityIdentifier("readrFontFamilyMenu")
    }

    private var selectedLabel: String {
        Self.options.first { $0.family == selection }?.label
            ?? selection.rawValue
    }
}
