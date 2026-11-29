// Shared Readr panel surface: compact leading serif heading, trailing
// actions/Done, hairline and a full-height theme-aware content surface.
// No navigation stack is introduced here: owners with push destinations
// retain their own stack. All supplied actions remain the original closures.

import SwiftUI

/// Shared sheet chrome — a theme-tinted surface with an optional
/// design title bar and a scrollable body. Wraps the content of the
/// 5 feature-#60 re-skinned sheets.
struct ReaderSheetChrome<Body: View, Leading: View, Trailing: View>: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    /// Visual-identity-v2 theme tokens for the sheet surface + ink.
    let theme: ReaderThemeV2
    /// Centred title — when nil, the title bar is omitted entirely
    /// (the AI sheet draws its own header).
    let title: String?
    /// Leading title-bar slot — at least 50pt (e.g. an action
    /// button). Defaults to empty.
    let leading: Leading
    /// Trailing title-bar slot — at least 50pt (e.g. a Done or
    /// Share button). Defaults to empty — and when empty, if `onClose`
    /// is provided, the design's default circular close button fills
    /// the slot (`vreader-panels.jsx` `Sheet`'s `trailing || <button>`).
    let trailing: Trailing
    /// Optional explicit-close action. When set and `trailing` is the
    /// empty default, the title bar shows the design's circular close
    /// button — matching the design `Sheet`'s fallback affordance.
    let onClose: (() -> Void)?
    /// The scrollable sheet body.
    @ViewBuilder let content: () -> Body

    init(
        theme: ReaderThemeV2,
        title: String?,
        onClose: (() -> Void)? = nil,
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Body
    ) {
        self.theme = theme
        self.title = title
        self.onClose = onClose
        self.leading = leading()
        self.trailing = trailing()
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            if let title {
                titleBar(title)
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.paper.ignoresSafeArea())
        .tint(palette.ink)
    }

    // MARK: - Title bar

    /// The design's title bar: a 50pt leading slot, a centred 17pt
    /// Source Serif 4 title, a 50pt trailing slot, and a 0.5pt
    /// hairline beneath.
    private func titleBar(_ title: String) -> some View {
        HStack(spacing: 12) {
            if Leading.self != EmptyView.self { leading }
            Text(title)
                .readrSerif(17, weight: .semibold, relativeTo: .headline)
                .foregroundStyle(palette.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            trailingSlot
                .fixedSize(horizontal: true, vertical: false)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { palette.line.frame(height: 0.5) }
    }

    /// The trailing title-bar slot. A caller-supplied `trailing` view
    /// takes precedence; otherwise, when `onClose` is set, the design's
    /// default circular close button fills the slot (the design
    /// `Sheet`'s `trailing || <close button>` fallback).
    @ViewBuilder
    private var trailingSlot: some View {
        HStack(spacing: 8) {
            if Trailing.self != EmptyView.self { trailing }
            if let onClose { closeButton(onClose) }
        }
    }

    /// The design's default sheet close button — a 28pt circular
    /// faint-wash disc with an `xmark` glyph (`vreader-panels.jsx`
    /// `Sheet`).
    private func closeButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("Done")
                .readrSans(14, weight: .medium, relativeTo: .callout)
                .lineLimit(1)
                .foregroundStyle(palette.ink)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("sheetCloseButton")
    }
}

// MARK: - Sheet surface token

extension ReaderThemeV2 {
    /// Sheet surface fill — the design's `Sheet` uses a hardcoded
    /// `#222020` for the dark-family themes and `#fcf8f0` for the
    /// light-family themes (`vreader-panels.jsx`: `t.isDark ?
    /// '#222020' : '#fcf8f0'`). Distinct from `paperColor` /
    /// `chromeColor` because a sheet floats above everything and the
    /// design gives it its own elevation tint.
    var sheetSurfaceColor: UIColor {
        UIColor(ReadrPalette(theme: self).paper)
    }

    /// Grouped-section card fill — the surface the design's `SettingsSheet`
    /// draws BEHIND each group of rows, elevated above `sheetSurfaceColor`
    /// (`vreader-panels.jsx`: card `background: t.isDark ?
    /// 'rgba(255,255,255,0.04)' : '#fff'`). App Settings pins the light
    /// `.paper` theme, so without this the grouped `Section` rows fall
    /// through to the appearance-aware system
    /// `secondarySystemGroupedBackground` — charcoal in Dark Mode, which
    /// renders the near-black `.paper` row labels nearly invisible
    /// (Bug #297 / GH #1328). Set as each Section's `.listRowBackground`.
    var sheetCardSurfaceColor: UIColor {
        UIColor(ReadrPalette(theme: self).elevated)
    }
}
