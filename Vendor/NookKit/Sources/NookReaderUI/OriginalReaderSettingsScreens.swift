// Adapted from NookiOS/SettingsView.swift, 336-637 and 1101-1124 at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
// Reading Fit (a separate calibration flow) and AI Summary are left out.
import NookKit
import SwiftUI

// MARK: - Reading

struct ReadingSettingsScreen: View {
    @AppStorage("markReadOnOpen") private var markReadOnOpen = true
    @AppStorage("markReadDelaySeconds") private var markReadDelaySeconds = 3
    @AppStorage("readerViewMode") private var readerViewMode = ReaderViewMode.reader
    @AppStorage("readerLinkBehavior") private var readerLinkBehavior = ReaderLinkBehavior.inApp
    @AppStorage(ReaderStore.longPressOpensBrowserKey) private var longPressOpensBrowser = false

    @AppStorage(ReaderStore.showReaderCommentsKey) private var showComments = true

    var body: some View {
        List {
            Section(String(localized: "Reading", bundle: .module)) {
                Toggle(String(localized: "Mark articles as read when opened", bundle: .module), isOn: $markReadOnOpen)
                Stepper(String(localized: "Mark as read after \(markReadDelaySeconds) seconds", bundle: .module), value: $markReadDelaySeconds, in: 0...30)
                    .disabled(!markReadOnOpen)
            }
            .warmRows()

            // Its own Section, not a row under In-App Browser: the parser decides
            // what the built-in reader shows as much as what the browser's reader
            // mode shows.
            Section(String(localized: "Article Parser", bundle: .module)) {
                // Host: the parser itself is chosen in Article reading, for every interface.
                Toggle(String(localized: "Show the page's comments", bundle: .module), isOn: $showComments)
            }
            .warmRows()

            Section(String(localized: "In-App Browser", bundle: .module)) {
                Picker(String(localized: "In-App Browser", bundle: .module), selection: $readerViewMode) {
                    ForEach(ReaderViewMode.allCases) { Text($0.label).tag($0) }
                }
                Picker(String(localized: "Links Open", bundle: .module), selection: $readerLinkBehavior) {
                    ForEach(ReaderLinkBehavior.allCases) { Text($0.label).tag($0) }
                }
                Toggle(String(localized: "Press and hold article to open browser", bundle: .module), isOn: $longPressOpensBrowser)
                Text("When on, press-and-hold the article body to open the in-app browser. The toolbar button opens it either way.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .warmRows()
        }
        .warmListBackground()
        .navigationTitle(String(localized: "Reading", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Reader

struct ReaderSettingsScreen: View {
    @AppStorage("readerFont") private var readerFont = ReaderFont.system
    @AppStorage("readerFontSize") private var readerFontSize = 18
    @AppStorage("readerLineHeight") private var readerLineHeight = 1.7
    @AppStorage("readerLetterSpacing") private var readerLetterSpacing = 0.0
    @AppStorage("readerBackgroundOption") private var readerBackgroundOption = ReaderColorOption.automatic
    @AppStorage("readerBackgroundHex") private var readerBackgroundHex = "#FFFFFF"
    @AppStorage("readerTextOption") private var readerTextOption = ReaderColorOption.automatic
    @AppStorage("readerTextHex") private var readerTextHex = "#1A1A1A"
    // Keep the original defaults key so people who already chose a side retain
    // that exact layout after the setting is reframed around control placement.
    @AppStorage("readerControlHand") private var defaultControlSide = ReaderControlSide.right
    @AppStorage("readerHandedness") private var readerHandedness = ReaderHandedness.right
    @AppStorage("readerAdaptiveControlsEnabled") private var adaptiveControlsEnabled = true

    private var backgroundColor: Binding<Color> {
        Binding { Color(hex: readerBackgroundHex) } set: { readerBackgroundHex = $0.hexString }
    }
    private var textColor: Binding<Color> {
        Binding { Color(hex: readerTextHex) } set: { readerTextHex = $0.hexString }
    }

    private var previewTypography: ReaderTypography {
        ReaderTypography(
            font: readerFont,
            fontSize: CGFloat(readerFontSize),
            lineHeightMultiple: readerLineHeight,
            letterSpacingEM: readerLetterSpacing
        )
    }

    var body: some View {
        List {
            Section {
                ReaderTypographyPreview(previewTypography)
                Picker(String(localized: "Font", bundle: .module), selection: $readerFont) {
                    ForEach(ReaderFont.allCases) { Text($0.label).tag($0) }
                }
                Stepper(String(localized: "Font Size: \(readerFontSize)", bundle: .module), value: $readerFontSize, in: 12...28)
                Stepper(String(localized: "Line Spacing: \(readerLineHeight.formatted(.number.precision(.fractionLength(1))))", bundle: .module), value: $readerLineHeight, in: 1.2...2.4, step: 0.1)
                Stepper(String(localized: "Letter Spacing: \(readerLetterSpacing.formatted(.number.precision(.fractionLength(2))))", bundle: .module), value: $readerLetterSpacing, in: -0.02...0.15, step: 0.01)
            } header: {
                Text("Typography", bundle: .module)
            } footer: {
                Text("Typography applies to the built-in article reader and to reader mode in the browser.", bundle: .module)
            }
            .warmRows()

            Section(String(localized: "Colors", bundle: .module)) {
                Picker(String(localized: "Background", bundle: .module), selection: $readerBackgroundOption) {
                    ForEach(ReaderColorOption.allCases) { Text($0.label).tag($0) }
                }
                if readerBackgroundOption == .custom {
                    ColorPicker(String(localized: "Background Color", bundle: .module), selection: backgroundColor, supportsOpacity: false)
                }
                Picker(String(localized: "Text", bundle: .module), selection: $readerTextOption) {
                    ForEach(ReaderColorOption.allCases) { Text($0.label).tag($0) }
                }
                if readerTextOption == .custom {
                    ColorPicker(String(localized: "Text Color", bundle: .module), selection: textColor, supportsOpacity: false)
                }
            }
            .warmRows()

            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Default Position", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 12) {
                        ForEach(ReaderControlSide.allCases) { side in
                            ReaderControlPositionChoice(
                                side: side,
                                isSelected: defaultControlSide == side
                            ) {
                                withAnimation(.snappy(duration: 0.25)) {
                                    defaultControlSide = side
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)

                Picker(String(localized: "Primary Hand", bundle: .module), selection: $readerHandedness) {
                    Text("Left Hand", bundle: .module).tag(ReaderHandedness.left)
                    Text("Right Hand", bundle: .module).tag(ReaderHandedness.right)
                }
                .pickerStyle(.segmented)

                Toggle(String(localized: "Adapt to scrolling side", bundle: .module), isOn: $adaptiveControlsEnabled)
            } header: {
                Text("Bottom Controls", bundle: .module)
            } footer: {
                Text("Choose your default control position separately from your primary hand. Adaptive mode keeps that layout while you scroll with your primary hand, mirrors it after several scrolls with the other hand, and restores it when you switch back.", bundle: .module)
            }
            .warmRows()
        }
        .warmListBackground()
        .navigationTitle(String(localized: "Reader", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A compact preview of the native reader bar. The accent-colored capsule shows
/// where the frequently used controls will sit, making the setting understandable
/// before someone has to leave Settings and open an article.
private struct ReaderControlPositionChoice: View {
    let side: ReaderControlSide
    let isSelected: Bool
    let action: () -> Void

    private var label: String {
        side == .left ? String(localized: "Left Side", bundle: .module) : String(localized: "Right Side", bundle: .module)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.045))

                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.secondary.opacity(0.22))
                            .frame(width: 46, height: 4)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.secondary.opacity(0.14))
                            .frame(width: 58, height: 4)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.secondary.opacity(0.14))
                            .frame(width: 52, height: 4)
                        Spacer(minLength: 4)
                    }
                    .padding(.top, 12)

                    HStack(spacing: 0) {
                        controlCapsule(highlighted: side == .left)
                        Spacer(minLength: 10)
                        controlCapsule(highlighted: side == .right)
                    }
                    // Host: this pictures physical sides of the screen.
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(7)
                }
                .frame(height: 76)

                HStack(spacing: 5) {
                    Text(label)
                        .font(.subheadline.weight(.semibold))
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.55))
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.22),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func controlCapsule(highlighted: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: highlighted ? "doc.plaintext" : "square.and.arrow.up")
            Image(systemName: highlighted ? "character.bubble" : "star")
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(highlighted ? Color.accentColor : Color.secondary)
        .padding(.horizontal, 7)
        .frame(height: 22)
        .background(.thinMaterial, in: Capsule())
        .overlay {
            Capsule()
                .stroke(
                    highlighted ? Color.accentColor.opacity(0.5) : Color.secondary.opacity(0.18),
                    lineWidth: 0.75
                )
        }
    }
}

/// Gives a `List`/`Form` the app's warm tone — hiding the default system grouped
/// background and letting `ListBackground` show through transparent rows — so
/// Settings matches the article list instead of the plain (or cool frosted)
/// system background.
extension View {
    /// Warm background for a Settings list. Rows must additionally use
    /// `.warmRows()` on each `Section` — a container-level row background does not
    /// reach grouped-list rows, leaving cool `secondarySystemGroupedBackground`
    /// cards, so the clear must be applied per-section.
    func warmListBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Color("ListBackground", bundle: .module).ignoresSafeArea())
            // Tighten the grouped list's generous section spacing (and the large
            // gap above the first section) so the top isn't mostly whitespace.
            .listSectionSpacing(.compact)
            .contentMargins(.top, 8, for: .scrollContent)
    }

    /// Clears a `Section`'s row cards so the warm background shows through. Applied
    /// per section because that reliably reaches the rows.
    func warmRows() -> some View {
        listRowBackground(Color.clear)
    }
}
