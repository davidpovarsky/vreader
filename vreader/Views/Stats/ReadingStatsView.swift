// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Stats/ReadingStatsView.swift.
// Host changes: the app's own reading sessions; no card for characters read, which the app
// does not record; the months of "All" in the order of time rather than of their names; the
// chart is read out; and a last row to the host's custom range and book table, which upstream
// has no place for.
import SwiftUI

struct ReadingStatsView: View {
    /// The host's seven periods, custom range and sortable table (`ReadingDashboardView`).
    let details: ReadingDashboardViewModel
    let theme: ReaderThemeV2
    let onDismiss: () -> Void
    @StateObject private var store: ReadingStatsStore

    @State private var selectedPeriod: Period = .today

    init(store: @autoclosure @escaping () -> ReadingStatsStore, details: ReadingDashboardViewModel,
         theme: ReaderThemeV2, onDismiss: @escaping () -> Void) {
        _store = StateObject(wrappedValue: store())
        self.details = details
        self.theme = theme
        self.onDismiss = onDismiss
    }

    // MARK: - Period

    enum Period: Int, CaseIterable {
        case today, week, month, all

        var label: String {
            switch self {
            case .today: homeText("Today")
            case .week: homeText("This Week")
            case .month: homeText("This Month")
            case .all: homeText("All")
            }
        }

        func dateRange(now: Date = Date(), calendar cal: Calendar = .current) -> (from: Date, to: Date) {
            switch self {
            case .today:
                return (cal.startOfDay(for: now), now)
            case .week:
                let start = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? now
                return (start, now)
            case .month:
                let start = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
                return (start, now)
            case .all:
                return (Date.distantPast, now)
            }
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                periodPicker
                ScrollView {
                    VStack(spacing: DSSpacing.lg) {
                        summarySection
                        barChartSection
                        topBooksSection
                        detailsLink
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.vertical, DSSpacing.lg)
                }
                .refreshable { await store.load() }
            }
            .yueduSettingsSurface()
            .navigationTitle(homeText("Reading Statistics"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(DSFont.fixed(size: 15, weight: .semibold))
                            .foregroundStyle(DSColor.textSecondary)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("readingDashboardDoneButton")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readingDashboardView")
        .task { await store.load() }
    }

    // MARK: - Period Picker

    private var periodPicker: some View {
        Picker(homeText("Time Range"), selection: $selectedPeriod) {
            ForEach(Period.allCases, id: \.rawValue) { period in
                Text(period.label).tag(period)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("readingStatsPeriod")
        .padding(.horizontal, DSSpacing.lg)
        .padding(.vertical, DSSpacing.md)
        .background(DSColor.background)
    }

    // MARK: - Filtered Sessions

    private var filteredSessions: [ReadingStatsSession] {
        let range = selectedPeriod.dateRange()
        return store.sessionsInRange(from: range.from, to: range.to)
    }

    // MARK: - Summary Section

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.md) {
                summaryCard(
                    icon: "clock.fill",
                    title: homeText("Reading Time"),
                    value: formatDuration(store.totalDuration(in: filteredSessions))
                )
            }
            if store.loadFailed {
                Text("Couldn't load reading stats. Pull to retry.")
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityIdentifier("readingDashboardError")
            }
        }
    }

    private func summaryCard(icon: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: icon)
                    .foregroundStyle(DSColor.accent)
                    .font(DSFont.caption)
                    .accessibilityHidden(true)
                Text(title)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
            }
            Text(value)
                .font(DSFont.headline)
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("readingDashboardHeroTotal")
        }
        .yueduSettingsCard()
    }

    // MARK: - Bar Chart Section

    private var barChartSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(homeText("Daily Reading (minutes)"))
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)

            let data = ReadingStatsChart.entries(for: selectedPeriod, sessions: filteredSessions)
            let maxVal = data.map(\.minutes).max() ?? 1
            let chartHeight: CGFloat = 120
            // Cap each bar's width so a sparse dataset (e.g. "All" with a single month of data)
            // renders as a real bar instead of one full-bleed block filling the whole plot.
            let barMaxWidth: CGFloat = 44

            HStack(alignment: .bottom, spacing: DSSpacing.xs) {
                ForEach(data.indices, id: \.self) { i in
                    let entry = data[i]
                    let barHeight = maxVal > 0
                        ? chartHeight * CGFloat(entry.minutes) / CGFloat(maxVal)
                        : 2
                    VStack(spacing: DSSpacing.xs) {
                        Rectangle()
                            .fill(DSColor.accent.opacity(0.8))
                            .frame(maxWidth: barMaxWidth)
                            .frame(height: max(2, barHeight))
                            .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
                        Text(entry.label)
                            .font(DSFont.caption2)
                            .foregroundStyle(DSColor.textSecondary)
                            .lineLimit(1)
                            // 24 hours or 31 days leave a label less than its own width.
                            .fixedSize()
                            .frame(maxWidth: data.count > 12 ? 0 : .infinity)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: chartHeight + 24)
            // The labels stay one line under fixed bars, as upstream's plot does.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(homeText("Daily Reading (minutes)"))
            .accessibilityValue(ReadingStatsChart.spokenValue(data))
            .accessibilityIdentifier("readingStatsChart")
        }
        .yueduSettingsCard()
    }

    // MARK: - Top Books Section

    private var topBooksSection: some View {
        let books = store.topBooks(limit: 5, sessions: filteredSessions)
        return VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(homeText("Most Read"))
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)

            if books.isEmpty {
                Text("No data yet")
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, DSSpacing.md)
            } else {
                ForEach(books.indices, id: \.self) { i in
                    let book = books[i]
                    HStack {
                        Text((i + 1).formatted())
                            .font(DSFont.caption)
                            .foregroundStyle(DSColor.textSecondary)
                            .frame(minWidth: 20, alignment: .center)
                        Text(book.bookTitle)
                            .font(DSFont.body)
                            .foregroundStyle(DSColor.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Text(formatDuration(book.duration))
                            .font(DSFont.caption)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    if i < books.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .yueduSettingsCard()
    }

    // MARK: - Host's details

    /// No upstream counterpart: its page has four periods and no table. The way to the host's.
    private var detailsLink: some View {
        NavigationLink {
            ReadingDashboardView(viewModel: details, theme: theme)
        } label: {
            HStack {
                Label(ReadingDashboardView.sheetTitle, systemImage: "tablecells")
                    .foregroundStyle(DSColor.textPrimary)
                    .labelStyle(IconConsistentLabelStyle())
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .yueduSettingsCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("readingStatsDetails")
    }

    // MARK: - Helpers

    private func formatDuration(_ seconds: TimeInterval) -> String {
        ReadingTimeFormatter.formatDuration(totalSeconds: Int(seconds))
    }
}

/// The chart's bars: upstream's `dailyMinutes()`, apart from the view so it can be tested.
enum ReadingStatsChart {
    struct Entry: Equatable {
        /// Under the bar; empty where upstream leaves a bar unnamed.
        let label: String
        /// What the bar stands for, for VoiceOver.
        let name: String
        let minutes: Int
    }

    static func entries(for period: ReadingStatsView.Period, sessions: [ReadingStatsSession],
                        now: Date = Date(), calendar cal: Calendar = .current) -> [Entry] {
        func minutes(_ matching: (Date) -> Bool) -> Int {
            Int(sessions.filter { matching($0.startDate) }.reduce(0) { $0 + $1.duration } / 60)
        }
        func days(_ count: Int, from start: Date, label: (Int, Date) -> String) -> [Entry] {
            (0..<count).map { offset in
                let day = cal.date(byAdding: .day, value: offset, to: start) ?? start
                return Entry(label: label(offset, day), name: day.formatted(.dateTime.weekday(.wide).day().month()),
                             minutes: minutes { cal.isDate($0, inSameDayAs: day) })
            }
        }

        switch period {
        case .today:
            return (0..<24).map { hour in
                Entry(label: hour % 4 == 0 ? hour.formatted() : "", name: hour.formatted(),
                      minutes: minutes { cal.component(.hour, from: $0) == hour })
            }
        case .week:
            guard let start = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) else { return [] }
            return days(7, from: start) { _, day in day.formatted(.dateTime.weekday(.abbreviated)) }
        case .month:
            guard let start = cal.date(from: cal.dateComponents([.year, .month], from: now)),
                  let range = cal.range(of: .day, in: .month, for: start) else { return [] }
            return days(range.count, from: start) { offset, _ in
                let day = offset + 1
                return day == 1 || day % 7 == 0 ? day.formatted() : ""
            }
        case .all:
            var byMonth: [Date: TimeInterval] = [:]
            for session in sessions {
                guard let month = cal.dateInterval(of: .month, for: session.startDate)?.start else { continue }
                byMonth[month, default: 0] += session.duration
            }
            return byMonth.sorted { $0.key < $1.key }.map { month, duration in
                Entry(label: month.formatted(.dateTime.month(.twoDigits).year(.twoDigits)),
                      name: month.formatted(.dateTime.month(.wide).year()), minutes: Int(duration / 60))
            }
        }
    }

    /// Only the bars that stand: thirty zeros say nothing.
    static func spokenValue(_ entries: [Entry]) -> String {
        let read = entries.filter { $0.minutes > 0 }
        guard !read.isEmpty else { return String(localized: "No data yet") }
        return read.map { "\($0.name): \($0.minutes.formatted())" }.joined(separator: ", ")
    }
}
