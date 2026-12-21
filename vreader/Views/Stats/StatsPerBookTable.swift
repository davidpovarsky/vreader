// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// The sortable per-book list, adapted from the top-books card of
// Modules/Features/Stats/ReadingStatsView.swift. The host's five sortable values do not fit
// in fixed columns once translated, so sorting is a scrolling row of chips and each book has
// a second line for its counts.
//
// - The view model owns the sort; the list renders rows in the order given.
// - Tapping the active chip flips the direction; another chip starts descending.
// - A book never read shows `—`.

import SwiftUI

/// The sortable per-book list.
struct StatsPerBookTable: View {

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let rows: [PerBookStatsRow]
    private let sort: ReadingDashboardSort
    private let onSort: (ReadingDashboardSort) -> Void

    /// `theme` is accepted for existing callers; the system palette draws the list.
    init(
        theme: ReaderThemeV2,
        rows: [PerBookStatsRow],
        sort: ReadingDashboardSort,
        onSort: @escaping (ReadingDashboardSort) -> Void
    ) {
        self.rows = rows
        self.sort = sort
        self.onSort = onSort
    }

    // MARK: - Sortable fields (WI-6c — 5 columns including last-read)

    /// The 5 designed columns, in render order.
    static let sortableFields: [ReadingDashboardSortField] = [
        .title, .readingTime, .highlights, .notes, .lastRead
    ]

    /// The header label for each column, pinned to the JSX design.
    /// `Read` is the WI-6c addition (`stats-followups-artboards.jsx`'s
    /// `PerBookTableAllFive` header).
    static func headerLabel(for field: ReadingDashboardSortField) -> String {
        switch field {
        case .title:       return String(localized: "Book")
        case .readingTime: return String(localized: "Time")
        case .highlights:  return String(localized: "Hl")
        case .notes:       return String(localized: "Notes")
        case .lastRead:    return String(localized: "Read")
        }
    }

    // MARK: - Testing seams

    var sortableFieldsForTesting: [ReadingDashboardSortField] {
        Self.sortableFields
    }

    var rowsForTesting: [PerBookStatsRow] { rows }

    /// Simulate a header tap — re-computes the new sort and invokes `onSort`.
    func headerTapForTesting(_ field: ReadingDashboardSortField) {
        onSort(nextSort(after: field))
    }

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            sortBar
            if rows.isEmpty {
                Text("No data yet")
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, DSSpacing.md)
            } else {
                LazyVStack(alignment: .leading, spacing: DSSpacing.md) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider() }
                        bookRow(row)
                    }
                }
            }
        }
        .yueduSettingsCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("statsPerBookTable")
    }

    // MARK: - Sort bar

    private var sortBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.sm) {
                ForEach(Self.sortableFields, id: \.self) { field in
                    let active = sort.field == field
                    DSChip(
                        title: Self.headerLabel(for: field),
                        isSelected: active,
                        trailingSystemImage: active
                            ? (sort.ascending ? "chevron.up" : "chevron.down") : nil,
                        onCard: true
                    ) { onSort(nextSort(after: field)) }
                    .accessibilityIdentifier("statsPerBookHeader-\(field.rawValue)")
                }
            }
        }
    }

    // MARK: - Row

    /// Upstream's title-and-duration row, with the host's three other values under it.
    private func bookRow(_ row: PerBookStatsRow) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                Text(row.title)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Spacer(minLength: DSSpacing.sm)
                Text(ReadingTimeFormatter.formatDuration(totalSeconds: row.readingSecondsInWindow))
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .fixedSize()
                    .accessibilityIdentifier("statsPerBookTime-\(row.bookFingerprintKey)")
            }
            HStack(spacing: DSSpacing.lg) {
                metric("highlighter", String(localized: "Highlights"), row.highlightsCount.formatted())
                    .accessibilityIdentifier("statsPerBookHl-\(row.bookFingerprintKey)")
                metric("note.text", String(localized: "Notes"), row.notesCount.formatted())
                    .accessibilityIdentifier("statsPerBookNotes-\(row.bookFingerprintKey)")
                metric("clock", String(localized: "Last read"), Self.lastReadCellText(for: row.lastReadAt))
                    .accessibilityIdentifier("statsPerBookLastRead-\(row.bookFingerprintKey)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("statsPerBookRow-\(row.bookFingerprintKey)")
    }

    private func metric(_ symbol: String, _ name: String, _ value: String) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: symbol)
            Text(value).monospacedDigit()
        }
        .font(DSFont.caption)
        .foregroundStyle(DSColor.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(value)
    }

    /// Compact text for the last-read value: `2h`, `1d`, `3d`, `5w`, `8mo`, `2y`, or `—`.
    /// Bucket boundaries match `ReadingTimeFormatter.formatRelativeLastRead` exactly.
    static func lastReadCellText(for date: Date?, relativeTo now: Date = Date()) -> String {
        guard let date else { return "—" }
        let elapsed = now.timeIntervalSince(date)
        // A future timestamp (clock skew between the position write and the
        // render) is the same case the Library formatter treats as "Just now";
        // here we shorten it to "0m" so the cell always fits.
        if elapsed < 60 { return String(localized: "\(0)m") }

        let minutes = Int(elapsed / 60)
        if minutes < 60 { return String(localized: "\(minutes)m") }

        let hours = Int(elapsed / 3_600)
        if hours < 24 { return String(localized: "\(hours)h") }

        let days = Int(elapsed / 86_400)
        if days < 7 { return String(localized: "\(days)d") }

        let weeks = days / 7
        if weeks < 5 { return String(localized: "\(weeks)w") }

        // Year boundary keyed on actual days, NOT `months >= 12` —
        // `days / 30` for the 360..364d range floors to 12 even though
        // `days / 365` floors to 0, producing the spurious "0y" token
        // Codex Gate-4 round-2 flagged. Gate the year branch on the
        // raw day count instead, so 360..364d stays in the months
        // bucket and only ≥365d emits a "Ny" token.
        if days < 365 {
            return String(localized: "\(days / 30)mo")
        }
        return String(localized: "\(days / 365)y")
    }

    // MARK: - Sort math

    /// Produce the new sort after tapping the header for `field`.
    /// - Tapping the active column flips `ascending`.
    /// - Tapping an inactive column makes it active in `desc`.
    private func nextSort(after field: ReadingDashboardSortField) -> ReadingDashboardSort {
        if sort.field == field {
            return ReadingDashboardSort(field: field, ascending: !sort.ascending)
        } else {
            return ReadingDashboardSort(field: field, ascending: false)
        }
    }
}
