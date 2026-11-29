// Purpose: Shared reader top chrome with Readr presentation.
// A single 44pt row preserves the host's safeAreaTop + 56 More-menu anchor.
// Compact layouts use icon-sized bilingual/catalog actions; regular layouts
// retain the complete status pills. Existing callbacks and gates are retained.
//
// @coordinates-with: ReaderBottomChrome.swift, ReaderChromeButton.swift,
//   ReaderThemeV2.swift, ReaderSafeAreaResolver.swift,
//   ReaderMorePopover.swift, ReaderContainerView+Sheets.swift
//   (composition site), BilingualPill.swift, BilingualLanguage.swift

import SwiftUI

/// Re-skinned top reader chrome (Feature #60 WI-6b). Composed once,
/// format-agnostic, in `ReaderContainerView`'s chrome overlay.
struct ReaderTopChrome: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var windowBarInsets: ReadrWindowBarInsets?
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    /// Visual-identity-v2 theme tokens for the active book.
    let theme: ReaderThemeV2
    /// Book title shown in the centered serif label.
    let title: String
    /// Whether the current reading position carries a bookmark — drives
    /// the filled vs. outline bookmark glyph. WI-6b callers pass `false`
    /// (the bookmark button posts a fire-and-forget request); wiring the
    /// live filled state is a tracked follow-up.
    let bookmarked: Bool
    /// Whether the ⋯ More control is the active popover anchor — draws
    /// the 6 % backdrop tint from the design.
    let moreActive: Bool
    /// Feature #56 WI-9 — whether bilingual reading mode is currently
    /// on for the open book. Combined with `bilingualLanguage` via
    /// `shouldShowBilingualPill(...)` to gate the pill render path.
    let bilingualActive: Bool
    /// Feature #56 WI-9 — the persisted target-language key from
    /// `PerBookSettings.bilingualTargetLanguage`. `nil` (book never
    /// configured / transient host state) suppresses the pill even
    /// when `bilingualActive` is `true`.
    let bilingualLanguage: String?
    /// Feature #99 WI-3: tap handler for the bilingual pill — the
    /// secondary re-entry to the translation settings. When non-nil
    /// the chrome wraps the (still presentational) pill in a Button
    /// with the designed press state; nil keeps today's static pill.
    let onBilingualPillTap: (() -> Void)?
    /// Optional catalog-origin save affordance. nil for every normal library book.
    /// The concrete pill lives in the isolated HomeSource feature layer.
    let onCatalogSave: (() -> Void)?
    let onBack: () -> Void
    let onSearch: () -> Void
    let onBookmark: () -> Void
    let onMore: () -> Void

    /// Convenience initialiser keeping the pre-WI-9 call sites
    /// (`bilingualActive` defaults to `false`, no pill rendered) so
    /// callers that don't yet wire bilingual state compile without
    /// edits. The full initialiser is preferred — synthesised default
    /// keeps that to one call site (`ReaderContainerView+Sheets`).
    init(
        theme: ReaderThemeV2,
        title: String,
        bookmarked: Bool,
        moreActive: Bool,
        bilingualActive: Bool = false,
        bilingualLanguage: String? = nil,
        onBilingualPillTap: (() -> Void)? = nil,
        onBack: @escaping () -> Void,
        onSearch: @escaping () -> Void,
        onBookmark: @escaping () -> Void,
        onMore: @escaping () -> Void,
        onCatalogSave: (() -> Void)? = nil
    ) {
        self.theme = theme
        self.title = title
        self.bookmarked = bookmarked
        self.moreActive = moreActive
        self.bilingualActive = bilingualActive
        self.bilingualLanguage = bilingualLanguage
        self.onBilingualPillTap = onBilingualPillTap
        self.onCatalogSave = onCatalogSave
        self.onBack = onBack
        self.onSearch = onSearch
        self.onBookmark = onBookmark
        self.onMore = onMore
    }

    var body: some View {
        VStack(spacing: 0) {
            // Background fill under the Dynamic Island / notch — the
            // window inset is read directly because the parent applies
            // `.ignoresSafeArea(.top)`, which zeroes GeometryReader.
            chromeBackground
                .frame(height: windowBarInsets?.top ?? ReaderSafeAreaResolver.windowSafeAreaTop)

            HStack(spacing: 0) {
                backButton
                titleWithPill
                    .frame(maxWidth: .infinity)
                trailingButtons
            }
            .frame(height: 44)
            .padding((windowBarInsets ?? .zero).horizontalPadding(minimum: 14, layoutDirection: layoutDirection))
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity)
            .background(chromeBackground)
            .overlay(alignment: .bottom) {
                palette.line.frame(height: 1)
            }
            .background {
                ReadrWindowBarProbe { windowBarInsets = $0 }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Bilingual pill helpers (Feature #56 WI-9)

    /// Whether to render `BilingualPill` for these inputs. Pure +
    /// static so tests pin the predicate without spinning up SwiftUI.
    ///
    /// Off → never render. On + nil language → never render
    /// (transient host state — safer to suppress than draw an empty
    /// pill). On + a key → render.
    static func shouldShowBilingualPill(
        bilingualActive: Bool,
        bilingualLanguage: String?
    ) -> Bool {
        guard bilingualActive else { return false }
        guard let key = bilingualLanguage, !key.isEmpty else { return false }
        return true
    }

    /// Resolves a per-book persisted language key through the registry
    /// fallback — the same fallback `BilingualPill` applies internally.
    /// Exposed so a chrome consumer can mirror the displayed language
    /// (e.g., XCUITest harnesses asserting the resolved key).
    static func resolvedPillLanguage(for language: String) -> String {
        BilingualLanguage.findOrDefault(key: language).key
    }

    // MARK: - Background

    /// Chrome surface: the theme `chrome` token, or a dark scrim over a
    /// Photo-theme background image so the chrome stays legible.
    private var chromeBackground: Color {
        theme.usesBackgroundImage
            ? Color.black.opacity(0.55)
            : palette.canvas
    }

    // MARK: - Back button

    private var backButton: some View {
        Button(action: onBack) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 17, weight: .medium))
                if horizontalSizeClass == .regular {
                    Text("Library")
                        .readrSans(14, relativeTo: .callout)
                }
            }
            .foregroundStyle(palette.ink)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to library")
        .accessibilityIdentifier(ReaderTopChromeSlot.back.accessibilityIdentifier)
    }

    // MARK: - Title

    /// Title and optional actions share the fixed-height row. At compact
    /// width, two 44pt actions still leave title space on a 320pt display.
    private var titleWithPill: some View {
        HStack(spacing: 0) {
            Text(title)
                .readrSerif(14.5, relativeTo: .headline)
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .layoutPriority(-1)
                .accessibilityIdentifier(ReaderTopChromeSlot.title.accessibilityIdentifier)
            if Self.shouldShowBilingualPill(
                bilingualActive: bilingualActive,
                bilingualLanguage: bilingualLanguage
            ), let resolvedKey = bilingualLanguage {
                let pill = bilingualBadge(language: resolvedKey)
                if let onBilingualPillTap {
                    Button(action: onBilingualPillTap) { pill }
                        .buttonStyle(BilingualPillButtonStyle(theme: theme))
                        .accessibilityIdentifier("readerBilingualPillButton")
                } else {
                    pill
                }
            }

            if let onCatalogSave {
                if horizontalSizeClass == .compact {
                    Button(action: onCatalogSave) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 17))
                            .foregroundStyle(palette.ink)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Save to Library")
                    .accessibilityIdentifier("catalogSaveToLibrary")
                } else {
                    CatalogReaderSavePill(theme: theme, action: onCatalogSave)
                        .frame(minHeight: 44)
                }
            }
        }
    }

    @ViewBuilder
    private func bilingualBadge(language: String) -> some View {
        let resolvedKey = BilingualLanguage.findOrDefault(key: language).key
        if horizontalSizeClass == .compact {
            Image(systemName: "character.bubble")
                .font(.system(size: 17))
                .foregroundStyle(palette.iris)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("Bilingual reading on, target language \(resolvedKey)")
                .accessibilityIdentifier(BilingualPill.accessibilityIdentifier)
        } else {
            BilingualPill(theme: theme, language: resolvedKey)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
    }

    // MARK: - Trailing icon buttons

    private var trailingButtons: some View {
        HStack(spacing: 0) {
            iconButton(
                systemName: "magnifyingglass",
                size: 18,
                tint: palette.ink,
                label: "Search in book",
                slot: .search,
                action: onSearch
            )
            iconButton(
                systemName: bookmarked ? "bookmark.fill" : "bookmark",
                size: 18,
                tint: palette.ink,
                label: bookmarked ? "Remove bookmark" : "Add bookmark",
                slot: .bookmark,
                action: onBookmark
            )
            iconButton(
                systemName: "ellipsis",
                size: 20,
                tint: palette.ink,
                label: "More",
                slot: .more,
                action: onMore,
                activeBackground: moreActive
            )
        }
    }

    /// A 36×36 circular chrome icon button matching the design's
    /// `iconBtnStyle`. `activeBackground` paints the design's faint
    /// backdrop tint (used by ⋯ while its popover is open).
    private func iconButton(
        systemName: String,
        size: CGFloat,
        tint: Color,
        label: String,
        slot: ReaderTopChromeSlot,
        action: @escaping () -> Void,
        activeBackground: Bool = false
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background {
                    if activeBackground {
                        Circle().fill(
                            theme.isDark
                                ? Color.white.opacity(0.08)
                                : Color.black.opacity(0.06)
                        )
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(slot.accessibilityIdentifier)
    }
}
