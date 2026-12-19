// Library identity and reading statistics in Readr's compact settings-card
// layout. Inputs, formatted copy, the Stats callback and testing seams remain
// unchanged; this component performs no fetches or persistence mutations.

import SwiftUI

/// The design's library-identity profile-header card.
struct SettingsProfileCard: View {

    /// The fixed header copy — the library-identity model (#862 Option
    /// A) never shows a user name.
    static let headerText = "Your library"

    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let theme: ReaderThemeV2
    private let bookCount: Int
    private let monthReadingSeconds: Int
    private let onOpenStats: () -> Void

    /// - Parameters:
    ///   - theme: the current sheet theme.
    ///   - bookCount: the library book count for the subline.
    ///   - monthReadingSeconds: this calendar month's reading seconds.
    ///   - onOpenStats: invoked when the Stats pill is tapped.
    init(
        theme: ReaderThemeV2,
        bookCount: Int,
        monthReadingSeconds: Int,
        onOpenStats: @escaping () -> Void
    ) {
        self.theme = theme
        self.bookCount = bookCount
        self.monthReadingSeconds = monthReadingSeconds
        self.onOpenStats = onOpenStats
    }

    // MARK: - Testing seams

    /// The closure the Stats button is wired to. A closure-only seam —
    /// it confirms the card invokes `onOpenStats`; the card posts no
    /// notification (that is WI-4's `SettingsView` wiring).
    var statsActionForTesting: () -> Void { onOpenStats }

    /// The header copy the card renders — always `Self.headerText`.
    var headerTextForTesting: String { Self.headerText }

    /// The subline copy the card renders.
    var sublineTextForTesting: String { sublineText }

    // MARK: - Body

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    glyphTile
                    summary
                        .frame(maxWidth: .infinity, alignment: .leading)
                    statsButton
                }
            } else {
                HStack(spacing: 10) {
                    glyphTile
                    summary
                    Spacer(minLength: 8)
                    statsButton
                }
            }
        }
        .padding(15)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ReadrPalette(theme: theme).elevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ReadrPalette(theme: theme).line, lineWidth: 1)
        )
    }

    // MARK: - Subviews

    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Your library")
                .readrSans(15, weight: .semibold, relativeTo: .subheadline)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
            Text(sublineText)
                .readrSans(12)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Readr's compact, unboxed icon column; the statistics are unchanged.
    private var glyphTile: some View {
        Image(systemName: "books.vertical")
            .font(.system(size: 13))
            .foregroundStyle(ReadrPalette(theme: theme).muted)
            .frame(width: 18)
            .accessibilityHidden(true)
    }

    /// The trailing pill-shaped Stats button.
    private var statsButton: some View {
        Button(action: onOpenStats) {
            Text("Stats")
                .readrSans(12, weight: .semibold)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(ReadrPalette(theme: theme).paper))
                .overlay(
                    Capsule()
                        .strokeBorder(ReadrPalette(theme: theme).line, lineWidth: 1)
                )
                .frame(minHeight: ReadrDesign.minimumTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settingsProfileStatsButton")
    }

    // MARK: - Copy

    private var sublineText: String {
        Self.summary(books: bookCount, seconds: monthReadingSeconds, locale: locale)
    }

    static func summary(books: Int, seconds: Int, locale: Locale) -> String {
        let language = locale.language.languageCode?.identifier ?? "en"
        let bundle = Bundle.main.path(forResource: language, ofType: "lproj")
            .flatMap { Bundle(path: $0) } ?? .main
        func localized(_ key: String, _ value: Int? = nil) -> String {
            let format = bundle.localizedString(forKey: key, value: nil, table: nil)
            guard let value else { return format }
            return String(format: format, locale: locale, Int64(value))
        }
        let count = switch books {
        case 1: localized("1 book")
        case 2: localized("2 books")
        default: localized("%lld books", books)
        }
        let duration = switch seconds {
        case 1..<3600: localized("<1h read this month")
        case 3600..<7200: localized("1h read this month")
        case 7200..<10800: localized("2h read this month")
        default: localized("%lldh read this month", max(0, seconds) / 3600)
        }
        return count + " · " + duration
    }
}

// MARK: - Card fills

/// The design's explicit `ProfileCardLibrary` fills, mirroring the JSX
/// formulas verbatim (`vreader-profile-stats.jsx`). Kept as a named
/// helper so the composition test can pin the exact colors and the card
/// uses the *designed* fills rather than substituted theme tokens.
enum SettingsProfileCardColors {

    /// Card background — design `t.isDark ? 'rgba(255,255,255,0.04)' : '#fff'`.
    static func cardBackground(isDark: Bool) -> Color {
        isDark
            ? Color(.sRGB, white: 1.0, opacity: 0.04)
            : Color(.sRGB, white: 1.0, opacity: 1.0)
    }

    /// Glyph-tile fill — design
    /// `t.isDark ? 'rgba(255,255,255,0.06)' : 'rgba(0,0,0,0.04)'`.
    static func glyphTileFill(isDark: Bool) -> Color {
        isDark
            ? Color(.sRGB, white: 1.0, opacity: 0.06)
            : Color(.sRGB, white: 0.0, opacity: 0.04)
    }

    /// Stats-pill fill — design
    /// `t.isDark ? 'rgba(255,255,255,0.08)' : 'rgba(60,40,20,0.08)'`.
    static func statsPillFill(isDark: Bool) -> Color {
        isDark
            ? Color(.sRGB, white: 1.0, opacity: 0.08)
            : Color(.sRGB, red: 60 / 255.0, green: 40 / 255.0, blue: 20 / 255.0, opacity: 0.08)
    }
}

// MARK: - Library glyph

/// The design's three-book-spine library glyph — three rounded
/// vertical bars of staggered height, mirroring the `<svg>` in
/// `ProfileCardLibrary`.
private struct ThreeBookSpineGlyph: View {
    let theme: ReaderThemeV2

    var body: some View {
        // The design SVG is 22×26 with three rects:
        //   x0.6  y3  6×20  fill accent
        //   x7.6  y0.6 6×22.4 fill dimmed-ink
        //   x14.6 y5  6×18  fill warm-brown
        HStack(alignment: .center, spacing: 1) {
            spine(height: 20, color: ReadrPalette(theme: theme).muted)
            spine(height: 22.4, color: ReadrPalette(theme: theme).ink.opacity(theme.isDark ? 0.7 : 0.5))
            spine(height: 18, color: warmBrown)
        }
        .frame(width: 22, height: 26)
    }

    /// One book spine — a 6pt-wide rounded bar of the given height.
    private func spine(height: CGFloat, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 1, style: .continuous)
            .fill(color)
            .frame(width: 6, height: height)
    }

    /// The design's third-spine color — `#8c6a4a` dark / `#5a3a3a` light.
    private var warmBrown: Color {
        theme.isDark
            ? Color(.sRGB, red: 0x8c / 255.0, green: 0x6a / 255.0, blue: 0x4a / 255.0)
            : Color(.sRGB, red: 0x5a / 255.0, green: 0x3a / 255.0, blue: 0x3a / 255.0)
    }
}
