// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Reader/ReaderQuickThemePanelView.swift and the capsule menus of
// ReadingStyleViews.swift (QuickPanelMenuLabel).
// Host changes: the tiles are the host's five reading themes. Yuedu's saved reading styles and
// backgrounds have no store here; the style menu's place holds the line spacing. Curl is not
// offered, because no page here can turn that way.
#if canImport(UIKit)
import SwiftUI

@MainActor
enum YueduPageTurnOption: String, CaseIterable, Identifiable {
    case slide, cover, none, scroll

    nonisolated var id: Self { self }

    var title: String {
        switch self {
        case .slide: yueduReaderText("Slide")
        case .cover: yueduReaderText("Cover")
        case .none: yueduReaderText("No animation")
        case .scroll: yueduReaderText("Scroll")
        }
    }

    var icon: String {
        switch self {
        case .slide: "arrow.left.square"
        case .cover: "square.on.square"
        case .none: "bolt.square"
        case .scroll: "doc.plaintext"
        }
    }

    static func current(_ store: ReaderSettingsStore, canPage: Bool) -> Self {
        guard canPage, store.epubLayout == .paged else { return .scroll }
        return switch store.pageTurnAnimation {
        case .slide: .slide
        case .cover: .cover
        case .none: .none
        }
    }

    func apply(to store: ReaderSettingsStore) {
        switch self {
        case .slide: store.pageTurnAnimation = .slide
        case .cover: store.pageTurnAnimation = .cover
        case .none: store.pageTurnAnimation = .none
        case .scroll: break
        }
        let layout: EPUBLayoutPreference = self == .scroll ? .scroll : .paged
        if store.epubLayout != layout { store.epubLayout = layout }
    }
}

struct YueduReaderThemePanel: View {
    @Bindable var store: ReaderSettingsStore
    /// False for a book that can only scroll.
    let canPage: Bool
    /// False for the fixed pages of a PDF: size, font and spacing change nothing there.
    let allowsTypography: Bool
    /// Nil where the format does not turn its own pages.
    let onStartAutoRead: (() -> Void)?
    let onCustomize: () -> Void

    @Environment(ReaderScreenBrightness.self) private var brightness
    /// The sheet is exactly as tall as what it holds.
    @State private var contentHeight = DSLayout.readerQuickPanelSheetHeight
    @State private var bottomSafeAreaInset: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                HStack(spacing: DSSpacing.md) {
                    if allowsTypography { fontSizeStepper }
                    pageTurnMenu
                        .frame(maxWidth: allowsTypography ? DSLayout.readerQuickPanelTopMenuWidth : .infinity)
                }
                if allowsTypography {
                    HStack(spacing: DSSpacing.md) {
                        spacingMenu
                        fontMenu
                    }
                }
                brightnessSlider
                backgroundRow.padding(.bottom, DSSpacing.lg)
                quickActionRow
            }
            .padding(DSSpacing.xl)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                if height > 0 { contentHeight = height }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        // The panel has its own bottom padding.
        .ignoresSafeArea(.container, edges: .bottom)
        .frame(maxWidth: DSLayout.readerReadableWidth)
        .frame(maxWidth: .infinity, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomSafeAreaInset = $0 }
        // A height detent excludes the bottom safe area, which UIKit adds back.
        .presentationDetents([.height(max(DSLayout.minimumTapTarget, contentHeight - bottomSafeAreaInset))])
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yueduReaderThemePanel")
    }

    // MARK: - Size and page turn

    private var fontSizeStepper: some View {
        HStack(spacing: 0) {
            fontSizeStepButton(-1, font: DSFont.body.weight(.semibold))
            Text(verbatim: Int(store.typography.fontSize).formatted())
                .font(DSFont.title3.weight(.medium).monospacedDigit())
                .foregroundStyle(DSColor.textPrimary)
                .frame(minWidth: DSSpacing.xxl)
            fontSizeStepButton(1, font: DSFont.title2.weight(.semibold))
        }
        .frame(maxWidth: .infinity, minHeight: DSLayout.readerQuickPanelTopControlHeight)
        .background(DSColor.neutralControlFill, in: Capsule())
        .shadow(color: DSColor.shadow, radius: 6, y: 1)
        // One adjustable element valued at the size, as upstream: two buttons never read it out.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(yueduReaderText("Text size"))
        .accessibilityValue(Int(store.typography.fontSize).formatted())
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: adjustFontSize(1)
            case .decrement: adjustFontSize(-1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("yueduReaderFontSize")
    }

    private func fontSizeStepButton(_ delta: CGFloat, font: Font) -> some View {
        Button { adjustFontSize(delta) } label: {
            Text(verbatim: "A")
                .font(font)
                .foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: DSLayout.readerQuickPanelTopControlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(QuickPanelSegmentButtonStyle())
        .buttonRepeatBehavior(.enabled)
    }

    /// The store keeps the size inside its own limits.
    private func adjustFontSize(_ delta: CGFloat) {
        store.typography.fontSize = (store.typography.fontSize + delta).rounded()
    }

    private var pageTurnMenu: some View {
        let current = YueduPageTurnOption.current(store, canPage: canPage)
        return Menu {
            Picker(yueduReaderText("Page turn"), selection: Binding(
                get: { current }, set: { $0.apply(to: store) })) {
                ForEach(canPage ? YueduPageTurnOption.allCases : [.scroll]) { option in
                    Label(option.title, systemImage: option.icon).tag(option)
                }
            }
        } label: {
            HStack(spacing: DSSpacing.xs) {
                Text(verbatim: current.title).lineLimit(1).minimumScaleFactor(0.8)
                Image(systemName: "chevron.down").font(DSFont.footnote).accessibilityHidden(true)
            }
            .font(DSFont.subheadline)
            .foregroundStyle(DSColor.textPrimary)
            .padding(.horizontal, DSSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: DSLayout.readerQuickPanelTopControlHeight)
            .background(DSColor.neutralControlFill, in: Capsule())
            .shadow(color: DSColor.shadow, radius: 6, y: 1)
            .contentShape(Capsule())
        }
        .accessibilityLabel(yueduReaderText("Page turn"))
        .accessibilityValue(current.title)
        .accessibilityIdentifier("yueduReaderPageTurn")
    }

    // MARK: - Spacing and font

    private static let spacings: [CGFloat] = [1.0, 1.2, 1.4, 1.6, 1.8, 2.0]

    private var spacingMenu: some View {
        let current = store.typography.lineSpacing
        let nearest = Self.spacings.min { abs($0 - current) < abs($1 - current) } ?? current
        return Menu {
            Picker(yueduReaderText("Line spacing"), selection: Binding(
                get: { nearest }, set: { store.typography.lineSpacing = $0 })) {
                ForEach(Self.spacings, id: \.self) { Text(verbatim: Self.spacingText($0)).tag($0) }
            }
        } label: {
            QuickPanelMenuLabel(caption: yueduReaderText("Line spacing"), value: Self.spacingText(current))
        }
        .accessibilityIdentifier("yueduReaderLineSpacing")
    }

    private static func spacingText(_ value: CGFloat) -> String {
        Double(value).formatted(.number.precision(.fractionLength(1)))
    }

    private var fontMenu: some View {
        let options = TypefacePillToggle.options
        let current = options.first { $0.family == store.typography.fontFamily }?.label
            ?? store.typography.fontFamily.rawValue
        return Menu {
            Picker(yueduReaderText("Font"), selection: $store.typography.fontFamily) {
                ForEach(options, id: \.family) { Text(LocalizedStringKey($0.label)).tag($0.family) }
            }
        } label: {
            QuickPanelMenuLabel(caption: yueduReaderText("Font"),
                                value: String(localized: String.LocalizationValue(current)))
        }
        .accessibilityIdentifier("yueduReaderFont")
    }

    // MARK: - Brightness

    private var brightnessSlider: some View {
        HStack(spacing: DSSpacing.md) {
            Image(systemName: "sun.min.fill").font(DSFont.body).accessibilityHidden(true)
            Slider(value: Binding(get: { brightness.level }, set: { brightness.set($0) }), in: 0.05...1.0)
                .tint(DSColor.textPrimary)
                .accessibilityLabel(yueduReaderText("Brightness"))
                .accessibilityIdentifier("yueduReaderBrightness")
            Image(systemName: "sun.max.fill").font(DSFont.body).accessibilityHidden(true)
        }
        .frame(minHeight: DSLayout.minimumTapTarget)
        .foregroundStyle(DSColor.textPrimary)
    }

    // MARK: - Backgrounds

    private var backgroundRow: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Text(verbatim: yueduReaderText("Reading background"))
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.md) {
                    ForEach(ReaderSettingsPanel.themePickerThemes, id: \.self) { theme in
                        Button { store.theme = theme } label: {
                            BackgroundTile(theme: theme, selected: store.theme == theme)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(ReaderSettingsPanel.themeDisplayName(theme))
                        .accessibilityAddTraits(store.theme == theme ? .isSelected : [])
                        .accessibilityIdentifier("yueduReaderBackground_\(theme.rawValue)")
                    }
                }
                .padding(.vertical, DSSpacing.xs)
                .padding(.horizontal, 2)
            }
        }
    }

    private var quickActionRow: some View {
        HStack(spacing: DSSpacing.md) {
            if let onStartAutoRead {
                Button(action: onStartAutoRead) {
                    Label(yueduReaderText("Auto read"), systemImage: "play.fill")
                }
                .buttonStyle(QuickPanelActionButtonStyle())
                .accessibilityIdentifier("yueduReaderAutoRead")
            }
            Button(action: onCustomize) {
                Label(yueduReaderText("Customize"), systemImage: "gear")
            }
            .buttonStyle(QuickPanelActionButtonStyle())
            .accessibilityIdentifier("yueduReaderCustomize")
        }
    }
}

/// A capsule with a small caption over the current choice.
private struct QuickPanelMenuLabel: View {
    let caption: String
    let value: String

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: caption)
                .font(DSFont.caption2)
                .foregroundStyle(DSColor.textSecondary)
            HStack(spacing: DSSpacing.xs) {
                Text(verbatim: value).font(DSFont.subheadline).lineLimit(1)
                Image(systemName: "chevron.down").font(DSFont.footnote).accessibilityHidden(true)
            }
            .foregroundStyle(DSColor.textPrimary)
        }
        .padding(.horizontal, DSSpacing.md)
        .frame(maxWidth: .infinity, minHeight: DSLayout.readerQuickPanelTopControlHeight)
        .background(DSColor.neutralControlFill, in: Capsule())
        .shadow(color: DSColor.shadow, radius: 6, y: 1)
        .contentShape(Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// One background's tile: its colour, its name, and the selection ring.
private struct BackgroundTile: View {
    let theme: ReaderThemeV2
    let selected: Bool

    var body: some View {
        let ink = Color(theme.inkColor)
        ZStack(alignment: .topTrailing) {
            Color(theme.backgroundColor)
            if theme.usesBackgroundImage {
                Image(systemName: "photo")
                    .foregroundStyle(ink.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text(verbatim: ReaderSettingsPanel.themeDisplayName(theme))
                .font(DSFont.caption)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .foregroundStyle(ink)
                .padding([.horizontal, .bottom], DSSpacing.sm)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            if selected {
                Image(systemName: "asterisk")
                    .font(DSFont.subheadline.weight(.semibold))
                    .foregroundStyle(ink.opacity(0.6))
                    .padding(.top, DSSpacing.sm)
                    .padding(.trailing, DSSpacing.md)
            }
        }
        .accessibilityHidden(true)
        .frame(width: DSLayout.readerQuickPanelBackgroundTileWidth,
               height: DSLayout.readerQuickPanelReadingBackgroundTileHeight)
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.xxl, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: DSRadius.xxl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.xxl, style: .continuous)
                .stroke(selected ? DSColor.textPrimary : DSColor.separator, lineWidth: selected ? 3 : 1)
        )
        .shadow(color: DSColor.shadow, radius: 6, y: 1)
    }
}

private struct QuickPanelActionButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DSFont.headline)
            .foregroundStyle(DSColor.textPrimary)
            .frame(maxWidth: .infinity, minHeight: DSLayout.readerQuickPanelControlHeight)
            .background(configuration.isPressed ? DSColor.neutralControlPressedFill : DSColor.neutralControlFill,
                        in: Capsule())
            .shadow(color: DSColor.shadow, radius: 6, y: 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(DSAnimation.readerFast, value: configuration.isPressed)
    }
}

private struct QuickPanelSegmentButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Capsule()
                    .fill(DSColor.neutralControlPressedFill)
                    .padding(DSSpacing.xs)
                    .opacity(configuration.isPressed ? 1 : 0)
                    .scaleEffect(configuration.isPressed || reduceMotion ? 1 : 0.85)
            )
            .animation(configuration.isPressed ? DSAnimation.readerFast : DSAnimation.standard,
                       value: configuration.isPressed)
    }
}

/// The brightness chosen while reading. The screen belongs to the whole device, so it goes back
/// to what it was when the reader closes or the app leaves the foreground.
@MainActor @Observable
final class ReaderScreenBrightness {
    private(set) var level = 0.5
    private var original: CGFloat?
    private var isPaused = false

    private var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState != .background }?.screen
    }

    /// Follows the device until the reader chooses.
    func refresh() {
        if original == nil, let screen { level = Double(screen.brightness) }
    }

    func set(_ value: Double) {
        guard let screen else { return }
        if original == nil { original = screen.brightness }
        level = value
        screen.brightness = value
    }

    func pause() {
        guard let original, !isPaused else { return }
        isPaused = true
        screen?.brightness = original
    }

    func resume() {
        guard original != nil, isPaused else { return }
        isPaused = false
        screen?.brightness = level
    }

    func restore() {
        if let original, !isPaused { screen?.brightness = original }
        original = nil
        isPaused = false
    }
}
#endif
