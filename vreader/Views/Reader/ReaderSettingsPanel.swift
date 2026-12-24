// Purpose: Readr-style appearance surface for VReader theme and typography.
// Provides theme picker, font size slider, line spacing slider,
// font family picker, CJK spacing toggle, Chinese-conversion picker, and
// live-preview text.
// When paged layout is selected, shows page turn animation picker and auto page turn toggle.
//
// The pinned Readr AppearancePopover uses a captioned VStack, a measured
// native sheet/popover and compact controls. All original bindings, capability
// gates and background-picker errors remain; VReader-only controls live in
// the same surface's explicit advanced disclosure.
//
// Key decisions:
// - Anchored to the native Display button: iPad popover, iPhone sheet.
// - All changes apply immediately (no "save" button needed).
// - Preview text updates live as settings change.
// - Readr's A/A stepper, theme dots and font menu retain all 5 VReader
//   themes (Paper / Sepia / Dark / OLED / Photo) and typography limits.
// - Compact layout suitable for half-sheet presentation.
//
// @coordinates-with: ReaderSettingsStore.swift, ReaderContainerView.swift,
//   ReaderSheetChrome.swift, SheetSectionContract.swift, ReaderThemeV2.swift

import PhotosUI
import SwiftUI

/// Settings panel for reader appearance.
struct ReaderSettingsPanel: View {
    /// Sheet dismissal — drives the `ReaderSheetChrome` close button
    /// (feature #60 WI-10). The system swipe-down dismiss still works
    /// too; this is the design `Sheet`'s explicit close affordance.
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: ReaderSettingsStore
    /// Fingerprint key for the currently open book (nil if no per-book support).
    var bookFingerprintKey: String?
    /// Base URL for per-book settings storage.
    var perBookBaseURL: URL?
    /// Capabilities of the current book's format. Used to gate settings whose
    /// effect depends on the active rendering path. When nil, the panel falls
    /// back to "available everywhere" — preserves backward compat for callers
    /// (and tests/previews) that don't supply the value.
    var formatCapabilities: FormatCapabilities? = nil
    /// The book's format identity. The Chinese-conversion gate is purely
    /// format-driven (feature #54 — TXT/MD have a native conversion path;
    /// EPUB/AZW3 do not yet; PDF never). When nil, that gate falls back to
    /// the conservative "disabled" default.
    var bookFormat: BookFormat? = nil
    /// The live TXT host reports whether its exact loaded text can paginate.
    /// A large chunked book keeps the user's preference for other books intact.
    var nativePagingAvailable: Bool? = nil
    var narrationService: TTSService? = nil
    var pdfReadingViewActive = false
    var pdfCapabilities: ReadrPDFCapabilities = .unavailable
    /// Whether per-book settings are currently enabled for this book.
    @State private var isPerBookEnabled = false
    @State private var perBookErrorMessage: String?
    /// Photo picker state for theme background (feature #32).
    @State private var backgroundPickerItem: PhotosPickerItem?
    /// Bug #134: surface theme-background load/save/remove failures.
    @State private var backgroundErrorMessage: String?
    @State private var showsAdvancedSettings = false
    @State private var measuredContentHeight: CGFloat = 0
    @State private var measuredHeaderHeight: CGFloat = 0

    /// The design theme for the sheet chrome — the reader's current
    /// `ReaderThemeV2` so the Display sheet's surface tint follows the
    /// book's theme. (Feature #60 WI-11: `store.theme` is now
    /// `ReaderThemeV2`, so no `asV2` projection is needed.)
    private var sheetTheme: ReaderThemeV2 { store.theme }

    /// Bug #285 / GH #1265: the panel's native `List` chrome (Section
    /// headers, `Toggle` / `Picker` / plain-`Text` labels, footers) was
    /// never theme-tinted — it stayed on the system `label` /
    /// `secondaryLabel` colours, which wash out against the fixed cream
    /// sheet surface in the light-family themes (worst in Sepia). The
    /// committed design `vreader-panels.jsx` colours every label from
    /// theme tokens (`SectionLabel` → `t.sub`; primary control labels →
    /// `t.ink`). This palette routes the native chrome through the
    /// active theme's tokens to restore that designed colouring.
    ///
    /// Exposed (not private) so `ReaderSettingsPanelContrastTests` can
    /// assert the resolved colours clear the project's two-bar WCAG
    /// convention over the panel surface — the same composition-test
    /// seam as `themePickerThemes`.
    struct ChromeLabelPalette {
        /// Primary row labels (Toggle / Picker / plain-Text) — the
        /// theme's `ink` token (design's primary control colour).
        let primary: UIColor
        /// Section headers + footer captions — the theme's `sub` token
        /// (design's `SectionLabel` / secondary colour).
        let secondary: UIColor
        /// Destructive-action label colour. The list-wide
        /// `.foregroundStyle(primary)` would otherwise repaint the
        /// destructive "Remove Background" button's system red in the
        /// theme ink (Gate-4 round-1 Medium). The light destructive ink is
        /// strengthened for contrast on Readr's warmer sepia surface.
        let destructive: UIColor

        init(theme: ReaderThemeV2) {
            self.primary = UIColor(ReadrPalette(theme: theme).ink)
            self.secondary = UIColor(ReadrPalette(theme: theme).muted)
            // The stronger light ink clears AA on Readr's sepia paper too.
            self.destructive = ReadrDesign.uiColor(theme.isDark ? 0xE88F8F : 0xB23D37)
        }
    }

    /// The resolved chrome-label palette for the active sheet theme.
    private var chromePalette: ChromeLabelPalette {
        ChromeLabelPalette(theme: sheetTheme)
    }

    /// SwiftUI `Color` for primary native chrome labels (Toggle / Picker
    /// / plain-Text row labels).
    private var primaryLabelColor: Color { Color(chromePalette.primary) }
    /// SwiftUI `Color` for secondary native chrome (Section headers, footers).
    private var secondaryLabelColor: Color { Color(chromePalette.secondary) }
    /// SwiftUI `Color` for destructive-action labels — keeps the
    /// "Remove Background" affordance red despite the list-wide ink
    /// `.foregroundStyle` (Gate-4 round-1 Medium; design's `#c44`).
    private var destructiveLabelColor: Color { Color(chromePalette.destructive) }

    /// The actual Appearance heading, exposed for the composition test.
    var sheetChromeTitleForTesting: String? {
        ReaderSheetKind.display.designTitle
    }

    var body: some View {
        appearanceSurface
        .onAppear { loadPerBookState() }
        .onChange(of: store.typography.fontSize) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.lineSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.fontFamily) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.cjkSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.theme) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.chineseConversion) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: backgroundPickerItem) { _, newItem in
            // Bug #134: surface failures instead of silently swallowing.
            guard let item = newItem else { return }
            Task {
                let data: Data
                do {
                    guard let loaded = try await item.loadTransferable(type: Data.self) else {
                        backgroundErrorMessage = String(localized: "Selected image returned no data.")
                        backgroundPickerItem = nil
                        return
                    }
                    data = loaded
                } catch {
                    backgroundErrorMessage = String(localized: "Could not load image: \(error.localizedDescription)")
                    backgroundPickerItem = nil
                    return
                }
                guard let image = UIImage(data: data) else {
                    backgroundErrorMessage = String(localized: "Could not decode image — unsupported format?")
                    backgroundPickerItem = nil
                    return
                }
                do {
                    try ThemeBackgroundStore.saveBackground(image, for: store.theme.rawValue)
                    store.useCustomBackground = true
                    // Feature #60 WI-12 (#795): signal cached readers
                    // (EPUB `data:` URL, ThemeBackgroundView) to re-read
                    // the file — `theme` / `useCustomBackground` are
                    // unchanged on a re-pick, so they need this nudge.
                    store.customBackgroundRevision += 1
                } catch {
                    backgroundErrorMessage = String(localized: "Could not save background: \(error.localizedDescription)")
                }
                backgroundPickerItem = nil
            }
        }
        .alert(
            "Background",
            isPresented: .init(
                get: { backgroundErrorMessage != nil },
                set: { if !$0 { backgroundErrorMessage = nil } }
            )
        ) {
            Button("OK") { backgroundErrorMessage = nil }
        } message: {
            Text(backgroundErrorMessage ?? "")
        }
        // Bug #209 / GH #804: `.accessibilityElement(children: .contain)`
        // makes the panel one container element so the identifier names
        // that single element (resolvable as `app.otherElements`) instead
        // of propagating onto — and duplicating across — the panel's
        // title, Close button, and settings list.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readerSettingsPanel")
    }

    /// The reference uses a compact captioned stack, with no List row chrome.
    /// The original slider stays beside the font controls; VReader's additional
    /// options stay in the same native surface under an explicit disclosure.
    /// The pinned close action remains reachable while long settings scroll.
    // Source: Readr acfa21a0 App/Views/Reader/AppearancePopover.swift.
    // The original heading, section spacing, padding and measured native
    // presentation are reused; VReader's extra controls remain reachable.
    private var isPDFPopover: Bool {
        bookFormat == .pdf && UIDevice.current.userInterfaceIdiom == .pad
    }

    private var appearanceSurface: some View {
        Group {
            if isPDFPopover {
                appearanceScroll
            } else {
                appearanceScroll
                    .presentationDetents(phoneDetents)
                    // A swipe on the settings scrolls them; the grabber resizes the sheet.
                    .presentationContentInteraction(.scrolls)
                    .presentationDragIndicator(.visible)
            }
        }
        .presentationBackground(ReadrPalette(theme: sheetTheme).elevated)
        .readrSans(14, relativeTo: .body)
        .foregroundStyle(primaryLabelColor)
        .tint(ReadrPalette(theme: sheetTheme).ink)
        .toggleStyle(ControlTrackToggleStyle(theme: sheetTheme))
    }

    /// Opened out, the settings are taller than the screen. With a detent of that height swipes did
    /// not scroll them, and the settings below the edge of the screen could not be reached.
    private var phoneDetents: Set<PresentationDetent> {
        if showsAdvancedSettings { return [.large] }
        guard measuredContentHeight > 0 else { return [.medium, .large] }
        return [.height(measuredHeaderHeight + measuredContentHeight), .large]
    }

    private var appearanceScroll: some View {
        VStack(spacing: 0) {
            // Outside the scroll view: on iPad it used to scroll away, and Done with it.
            appearanceHeader
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                    if abs(measuredHeaderHeight - $0) > 0.5 { measuredHeaderHeight = $0 }
                }
            ScrollView {
                appearanceContent
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                        if abs(measuredContentHeight - $0) > 0.5 {
                            measuredContentHeight = $0
                        }
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(ReadrPalette(theme: sheetTheme).elevated)
        .frame(height: UIDevice.current.userInterfaceIdiom == .pad
               ? min(max(measuredHeaderHeight + measuredContentHeight, 1), isPDFPopover ? 360 : 600) : nil)
    }

    private var appearanceHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Appearance")
                .font(.system(size: 17, weight: .semibold, design: .serif))
                .foregroundStyle(ReadrPalette(theme: sheetTheme).ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            // Keep the existing VReader explicit close contract in addition
            // to the native outside-tap dismissal.
            Button { dismiss() } label: {
                Text("Done")
                    .font(.system(size: 14, weight: .medium))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("sheetCloseButton")
        }
        .padding([.horizontal, .top], 20)
        .padding(.bottom, 9)
    }

    private var appearanceContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            displaySectionList
        }
        .padding([.horizontal, .bottom], 20)
        .padding(.top, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Theme

    /// The themes the picker offers — Feature #60 WI-11: all 5
    /// `ReaderThemeV2` cases (Paper / Sepia / Dark / OLED / Photo), in
    /// the design bundle's `THEMES` declaration order. Exposed
    /// `static` for the WI-11 composition-contract test.
    static var themePickerThemes: [ReaderThemeV2] { ReaderThemeV2.allCases }

    /// Human label for a theme swatch caption — matches the design
    /// bundle's `name` field (`vreader-themes.jsx`).
    static func themeDisplayName(_ theme: ReaderThemeV2) -> String {
        switch theme {
        case .paper: return String(localized: "Paper")
        case .sepia: return String(localized: "Sepia")
        case .dark:  return String(localized: "Dark")
        case .oled:  return "OLED"
        case .photo: return String(localized: "Photo")
        }
    }

    /// The Display sheet's section list. Extracted from the `List` builder so
    /// the 15-section tuple type is erased behind `some View`: inlining the
    /// builder plus the `.foregroundStyle` / `.tint` / `.toggleStyle` modifier
    /// chain on the `List` exceeded the Swift type-checker's single-expression
    /// budget ("unable to type-check in reasonable time").
    @ViewBuilder
    private var displaySectionList: some View {
        themeSection
        if typographyControlsEnabled {
            fontFamilySection
            lineSpacingSection
        }
        epubLayoutSection
        if let narrationService {
            ReadrAppearanceSection {
                ReadrNarrationVoicePicker(service: narrationService, theme: sheetTheme)
            } header: { sectionHeader("Voice") }
        }
        if bookFormat == .pdf {
            ReadrPDFDisplayControl(capabilities: pdfCapabilities, theme: sheetTheme)
        }
        if typographyControlsEnabled { fontSizeSection }
        DisclosureGroup(isExpanded: $showsAdvancedSettings) {
            VStack(alignment: .leading, spacing: 18) {
                advancedSectionList
            }
            .padding(.top, 12)
        } label: {
            Text("More appearance settings")
                .frame(minHeight: 44)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readerAdvancedAppearance")
    }

    @ViewBuilder
    private var advancedSectionList: some View {
        if store.epubLayout == .paged && typographyControlsEnabled {
            pageTurnAnimationSection
            // Bug #156 / GH #456: only render the Auto Page Turn toggle for
            // formats whose reader host actually wires `AutoPageTurner`. Today
            // that's TXT and MD only — EPUB / PDF / AZW3 / MOBI / Unified hosts
            // don't observe `store.autoPageTurn`, so the toggle would silently
            // no-op for those formats. Defaulting to "show" when capabilities
            // aren't supplied keeps tests/previews/legacy callers working.
            if formatCapabilities?.contains(.autoPageTurn) ?? true {
                autoPageTurnSection
            }
        }
        if typographyControlsEnabled {
            themeBackgroundSection
            cjkSection
        }
        if showsChineseConversion { chineseConversionSection }
        if bookFingerprintKey != nil { perBookSection }
        if typographyControlsEnabled { previewSection }
    }

    /// A Section header tinted with the theme's `sub` token (Bug #285 /
    /// GH #1265 — matches the design's `SectionLabel` = `t.sub`). Section
    /// header `Text` ignores the list-wide `.foregroundStyle`, so the
    /// colour is applied explicitly here.
    @ViewBuilder
    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .readrSans(11, weight: .medium, relativeTo: .caption)
            .textCase(.uppercase)
            .tracking(1.5)
            .foregroundStyle(secondaryLabelColor)
    }

    /// A Section footer caption tinted with the theme's `sub` token
    /// (Bug #285). Footers are secondary text per the design.
    @ViewBuilder
    private func sectionFooter(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .readrSans(11.5, relativeTo: .caption)
            .foregroundStyle(secondaryLabelColor)
    }

    @ViewBuilder
    private var themeSection: some View {
        ReadrAppearanceSection {
            ReadrAppearanceControls(
                fontSize: $store.typography.fontSize,
                theme: $store.theme,
                allowsFontAdjustment: typographyControlsEnabled
            )
        } header: {
            sectionHeader(typographyControlsEnabled ? "Text & theme" : "Theme")
        }
    }

    // MARK: - Theme Background (A04, feature #32)

    @ViewBuilder
    private var themeBackgroundSection: some View {
        ReadrAppearanceSection {
            Toggle("Custom Background", isOn: $store.useCustomBackground)
                .accessibilityLabel("Custom background")

            if store.useCustomBackground {
                HStack {
                    Text("Opacity")
                    Slider(value: $store.backgroundOpacity, in: 0.05...1, step: 0.05)
                        .accessibilityLabel("Background opacity")
                    Text(store.backgroundOpacity, format: .percent.precision(.fractionLength(0)))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(secondaryLabelColor)
                        .frame(width: 36)
                }

                PhotosPicker(selection: $backgroundPickerItem, matching: .images) {
                    Label("Choose Image", systemImage: "photo.on.rectangle")
                }
                .accessibilityLabel("Choose background image")

                Button(role: .destructive) {
                    // Bug #134: surface removeBackground failures.
                    do {
                        try ThemeBackgroundStore.removeBackground(for: store.theme.rawValue)
                        store.useCustomBackground = false
                    } catch {
                        backgroundErrorMessage = String(localized: "Could not remove background: \(error.localizedDescription)")
                    }
                } label: {
                    Label("Remove Background", systemImage: "trash")
                        // Bug #285 / GH #1265 (Gate-4 Medium): restore the
                        // destructive red the list-wide ink `.foregroundStyle`
                        // would otherwise repaint, using the design's `#c44`.
                        .foregroundStyle(destructiveLabelColor)
                }
                .accessibilityLabel("Remove background image")
            }
        }
    }

    // MARK: - EPUB Layout

    @ViewBuilder
    private var epubLayoutSection: some View {
        ReadrAppearanceSection {
            ReadrReadingLayoutControl(selection: readingLayoutBinding,
                choices: availableReadingLayouts,
                theme: sheetTheme, onSelection: { dismiss() })
        } header: {
            sectionHeader("Layout")
        }
    }

    var availableReadingLayouts: [ReadrReadingLayout] {
        guard nativePagingAvailable != false else { return [.scroll] }
        return supportsFacingPages ? [.scroll, .singlePage, .twoPages] : [.scroll, .singlePage]
    }

    /// PDF text has no conversion path in either of its views.
    var showsChineseConversion: Bool {
        Self.chineseConversionDisableReason(for: bookFormat) != .formatUnsupported
    }

    /// Fixed PDF pages cannot reflow: their text controls are absent, not
    /// disabled. PDF Reading View and the text formats keep all of them.
    var typographyControlsEnabled: Bool {
        bookFormat != .pdf || (pdfReadingViewActive && pdfCapabilities.canReadText)
    }

    /// Exposed to composition tests: reading a fallback never rewrites defaults.
    var readingLayoutBinding: Binding<ReadrReadingLayout> {
        Binding(get: {
            nativePagingAvailable == false || store.epubLayout == .scroll ? .scroll
                : (supportsFacingPages && store.prefersFacingPages ? .twoPages : .singlePage)
        }, set: { layout in
            guard nativePagingAvailable != false else { return }
            switch layout {
            case .scroll: store.epubLayout = .scroll
            case .singlePage: store.prefersFacingPages = false; store.epubLayout = .paged
            case .twoPages: store.prefersFacingPages = true; store.epubLayout = .paged
            }
        })
    }

    private var supportsFacingPages: Bool {
        guard nativePagingAvailable != false else { return false }
        if bookFormat == .pdf { return pdfReadingViewActive && pdfCapabilities.canReadText }
        return ReadrReadingLayout.supportsFacingPages(format: bookFormat,
            readium: FeatureFlags.shared.isEnabled(.readiumEPUBEngine))
    }

    // MARK: - Page Turn Animation (B11)

    @ViewBuilder
    private var pageTurnAnimationSection: some View {
        ReadrAppearanceSection {
            ThemedSegmentedPicker(
                options: [(String(localized: "None"), PageTurnAnimation.none),
                          (String(localized: "Slide"), PageTurnAnimation.slide),
                          (String(localized: "Cover"), PageTurnAnimation.cover)],
                selection: $store.pageTurnAnimation,
                theme: sheetTheme,
                accessibilityLabel: String(localized: "Page turn animation")
            )
            .frame(minHeight: 44)
        }
    }

    // MARK: - Auto Page Turn (B10)

    @ViewBuilder
    private var autoPageTurnSection: some View {
        ReadrAppearanceSection {
            Toggle("Auto Page Turn", isOn: $store.autoPageTurn)
                .accessibilityLabel("Auto page turn")
                .accessibilityIdentifier("autoPageTurnToggle")

            if store.autoPageTurn {
                HStack {
                    Text("Interval")
                    Spacer()
                    Slider(
                        value: $store.autoPageTurnInterval,
                        in: 1...60,
                        step: 1
                    )
                    .frame(maxWidth: 160)
                    .accessibilityLabel("Auto page turn interval")
                    .accessibilityIdentifier("autoPageTurnIntervalSlider")
                    Text(Duration.seconds(store.autoPageTurnInterval), format: .units(allowed: [.seconds], width: .abbreviated))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(secondaryLabelColor)
                        .frame(width: 32)
                }
            }
        }
    }

    // MARK: - Font Size

    /// Feature #66 WI-1: the design's custom accent-track `SettingsSliderRow`
    /// (`vreader-panels.jsx` `SliderRow`) replaces the native `Slider`.
    @ViewBuilder
    private var fontSizeSection: some View {
        ReadrAppearanceSection {
            SettingsSliderRow(
                value: Binding(
                    get: { store.typography.fontSize },
                    set: { store.typography.fontSize = $0 }
                ),
                range: TypographySettings.fontSizeRange,
                step: 1,
                leading: .text("Aa", size: 12),
                trailing: .text("Aa", size: 22),
                accessibilityLabel: String(localized: "Font size"),
                theme: sheetTheme
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            sectionHeader("Font Size")
        }
    }

    // MARK: - Line Spacing

    /// Feature #66 WI-1: `SettingsSliderRow` replaces the native `Slider`.
    /// The design's `lines-tight` / `lines-loose` SVG pictograms map to
    /// the closest stable SF Symbols (dense block vs three spaced lines).
    @ViewBuilder
    private var lineSpacingSection: some View {
        ReadrAppearanceSection {
            SettingsSliderRow(
                value: Binding(
                    get: { store.typography.lineSpacing },
                    set: { store.typography.lineSpacing = $0 }
                ),
                range: TypographySettings.lineSpacingRange,
                step: 0.1,
                leading: .symbol("text.justify"),
                trailing: .symbol("line.3.horizontal"),
                accessibilityLabel: String(localized: "Line spacing"),
                theme: sheetTheme
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            sectionHeader("Line Spacing")
        }
    }

    // MARK: - Font Family

    /// Feature #66 WI-2: the design's `TypefacePillToggle`
    /// (`vreader-panels.jsx` "Font" pill) replaces the native segmented
    /// `Picker`. Behavior-preserving re-skin — it presents the same three
    /// `ReaderFontFamily` options this picker offered (System / Serif /
    /// Monospace), not the design's 2-option reduction (plan §2).
    @ViewBuilder
    private var fontFamilySection: some View {
        ReadrAppearanceSection {
            TypefacePillToggle(
                selection: $store.typography.fontFamily,
                accessibilityLabel: String(localized: "Font family"),
                theme: sheetTheme
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            sectionHeader("Font")
        }
    }

    // MARK: - CJK Spacing

    @ViewBuilder
    private var cjkSection: some View {
        ReadrAppearanceSection {
            Toggle("CJK Character Spacing", isOn: $store.typography.cjkSpacing)
                .accessibilityLabel("CJK character spacing")
        }
    }

    // MARK: - Chinese Conversion (E04)

    /// Why the picker is disabled, used to pick the right footer/hint copy.
    /// Returns nil when the picker is enabled.
    /// Internal (not private) so `ReaderSettingsPanelChineseConversionGateTests` can test directly.
    enum ChineseConversionDisableReason: Equatable {
        case nativeMode        // EPUB/AZW3 — no native conversion path yet (#54 Phase D)
        case formatUnsupported // format never supports conversion (PDF)
    }
    private var chineseConversionDisableReason: ChineseConversionDisableReason? {
        Self.chineseConversionDisableReason(for: bookFormat)
    }

    /// Testable static helper — the Chinese-conversion picker gate.
    ///
    /// Purely format-driven (feature #54 retired the Native/Unified toggle, so
    /// the gate no longer depends on a reading mode):
    /// - **TXT / MD** → `nil` (enabled). Both apply `SimpTradTransform` natively
    ///   before `TXTAttributedStringBuilder` / `MDFileLoader` parse.
    /// - **EPUB / AZW3** → `.nativeMode`. These are JS-rendered and have no
    ///   native conversion path yet — feature #54 Phase D wires one.
    /// - **PDF** → `.formatUnsupported`. No text-transform path at all.
    /// - **nil / unknown format** → `.nativeMode` (conservative — no proven
    ///   native conversion path).
    ///
    /// - Important: `SimpTradTransform` (Hans-Hant ICU) produces 1:1 UTF-16
    ///   mappings for BMP CJK characters, so reading-position and highlight
    ///   offsets saved in source-text coordinates remain valid in the
    ///   transformed display text.
    static func chineseConversionDisableReason(
        for format: BookFormat?
    ) -> ChineseConversionDisableReason? {
        switch format {
        case .txt, .md:
            return nil
        case .pdf:
            return .formatUnsupported
        case .epub, .azw3, nil:
            return .nativeMode
        }
    }

    @ViewBuilder
    private var chineseConversionSection: some View {
        ReadrAppearanceSection {
            ThemedSegmentedPicker(
                options: [(String(localized: "None"), ChineseConversionDirection.none),
                          (String(localized: "Simp \u{2192} Trad"), ChineseConversionDirection.simpToTrad),
                          (String(localized: "Trad \u{2192} Simp"), ChineseConversionDirection.tradToSimp)],
                selection: $store.chineseConversion,
                theme: sheetTheme,
                accessibilityLabel: String(localized: "Chinese text conversion"),
                accessibilityIdentifier: "chineseTextPicker"
            )
            .frame(minHeight: 44)
            .disabled(chineseConversionDisableReason != nil)
            .accessibilityHint(chineseConversionAccessibilityHint)
        } footer: {
            chineseConversionFooter
        }
    }

    private var chineseConversionAccessibilityHint: String {
        switch chineseConversionDisableReason {
        case nil:
            return String(localized: "Choose conversion direction between Simplified and Traditional Chinese")
        case .nativeMode:
            return String(localized: "Disabled — Chinese conversion is not yet available for this book's format")
        case .formatUnsupported:
            return String(localized: "Disabled — this book's format does not support text conversion")
        }
    }

    @ViewBuilder
    private var chineseConversionFooter: some View {
        switch chineseConversionDisableReason {
        case nil:
            EmptyView()
        case .nativeMode:
            sectionFooter("Chinese text conversion is not yet available for this book's format.")
        case .formatUnsupported:
            sectionFooter("Not supported for this book's format.")
        }
    }

    // MARK: - Per-Book Settings (A05)

    @ViewBuilder
    private var perBookSection: some View {
        ReadrAppearanceSection {
            Toggle("Custom settings for this book", isOn: Binding(
                get: { isPerBookEnabled }, set: { setPerBookEnabled($0) }))
                .accessibilityLabel("Custom settings for this book")
            if let perBookErrorMessage {
                Text(perBookErrorMessage).foregroundStyle(.red)
                    .accessibilityIdentifier("perBookAppearanceSaveError")
            }
        }
    }

    private func loadPerBookState() {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        isPerBookEnabled = PerBookSettingsStore.settings(for: key, baseURL: baseURL)?.hasAppearanceOverride == true
        if isPerBookEnabled { store.enablePerBookOverrides() }
    }

    private func setPerBookEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try savePerBookSnapshot()
                store.enablePerBookOverrides()
            } else {
                try deletePerBookOverride()
            }
            isPerBookEnabled = enabled
            perBookErrorMessage = nil
        } catch {
            perBookErrorMessage = String(localized: "Could not save this book's settings: \(error.localizedDescription)")
        }
    }

    private func savePerBookSnapshot() throws {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        // `readingMode` is intentionally omitted (feature #54 removed the
        // picker); the `PerBookSettingsOverride.readingMode` field is
        // removed entirely in WI-5.
        // Preserve sibling per-book fields such as bilingual language and mode.
        try PerBookSettingsStore.update(for: key, baseURL: baseURL) { override in
            override.fontSize = store.typography.fontSize
            override.fontName = store.typography.fontFamily.rawValue
            override.lineSpacing = store.typography.lineSpacing
            override.letterSpacing = store.typography.cjkSpacing ? store.typography.fontSize * 0.05 : 0
            override.themeName = store.theme.rawValue
        }
    }

    private func deletePerBookOverride() throws {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        try PerBookSettingsStore.clearAppearance(for: key, baseURL: baseURL)
        // Bug #147: re-resolve from globals so the live reader reflects
        // the new state immediately. Without this, the live store keeps
        // whatever appearance values were applied while the override was
        // active until the user closes and reopens the reader. Other per-book
        // fields remain in the same file.
        store.reconcileFromDefaults()
    }

    private func syncPerBookIfEnabled() {
        guard isPerBookEnabled else { return }
        do {
            try savePerBookSnapshot()
            perBookErrorMessage = nil
        } catch {
            perBookErrorMessage = String(localized: "Could not save this book's settings: \(error.localizedDescription)")
        }
    }

    // MARK: - Preview

    @ViewBuilder
    private var previewSection: some View {
        ReadrAppearanceSection {
            Text(previewText)
                .font(previewFont)
                .tracking(store.cjkLetterSpacing)
                .lineSpacing(store.lineSpacingPoints)
                .foregroundStyle(Color(store.uiTextColor))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(store.uiBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } header: {
            sectionHeader("Preview")
        }
    }

    private var previewText: String {
        if store.typography.cjkSpacing {
            return String(localized: "The quick brown fox jumps over the lazy dog.") + "\n\u{6587}\u{5B57}\u{306E}\u{8868}\u{793A}\u{30B5}\u{30F3}\u{30D7}\u{30EB}\u{3067}\u{3059}\u{3002}"
        }
        return String(localized: "The quick brown fox jumps over the lazy dog.")
    }

    /// SwiftUI Font preview for the settings panel's typography preview.
    /// Per Feature #60 WI-1, resolves via `ReaderTypography.body(...)` for
    /// non-system cases so the dormant `.sourceSerif4` and `.inter`
    /// families show the correct fallback face (Georgia / system sans)
    /// until WI-1b bundles the binaries.
    private var previewFont: Font {
        let size = store.typography.fontSize
        switch store.typography.fontFamily {
        case .system:
            return .system(size: size)
        case .monospace:
            return .system(size: size, design: .monospaced)
        case .serif, .sourceSerif4, .inter:
            return Font(ReaderTypography.body(
                for: store.typography.fontFamily, size: size
            ))
        }
    }
}
