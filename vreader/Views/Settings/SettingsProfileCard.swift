// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// Library identity and reading statistics, adapted from Modules/Features/Settings/
// ProfileView.swift (AccountRowContent) and UserDetailView.swift (the statistics row).
// The component performs no fetches or persistence mutations.

import SwiftUI

/// The design's library-identity profile-header card.
struct SettingsProfileCard: View {

    /// The fixed header copy — the library-identity model (#862 Option
    /// A) never shows a user name.
    static let headerText = "Your library"

    @Environment(\.locale) private var locale

    private let bookCount: Int
    private let monthReadingSeconds: Int
    private let onOpenStats: () -> Void

    /// - Parameters:
    ///   - theme: accepted for existing callers; the system palette draws the rows.
    ///   - bookCount: the library book count for the subline.
    ///   - monthReadingSeconds: this calendar month's reading seconds.
    ///   - onOpenStats: invoked when the Stats row is tapped.
    init(
        theme: ReaderThemeV2,
        bookCount: Int,
        monthReadingSeconds: Int,
        onOpenStats: @escaping () -> Void
    ) {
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

    /// Two rows of the form's first section: who the library is, then its statistics.
    var body: some View {
        HStack(spacing: 15) {
            Image(systemName: "books.vertical.circle.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 50, height: 50)
                .foregroundStyle(DSColor.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Your library")
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary)
                Text(sublineText)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        // The first row measures the form's scroll for the title's fade.
        .rootTabTitleScrollAnchor()

        DSSettingsRow(
            icon: "chart.bar.fill",
            title: String(localized: "Stats"),
            action: onOpenStats
        )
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
