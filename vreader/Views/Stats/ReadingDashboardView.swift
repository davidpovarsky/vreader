// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// The host's details behind the statistics page (ReadingStatsView.swift): seven periods, a custom range
// and a sortable table of books. Upstream has no counterpart, so this keeps its plain cards.

import SwiftUI

/// Pushed from the statistics page.
struct ReadingDashboardView: View {

    /// The page's title, and the row's that opens it.
    static var sheetTitle: String { homeText("By Book and Date Range") }

    @Bindable private var viewModel: ReadingDashboardViewModel
    private let theme: ReaderThemeV2

    init(
        viewModel: ReadingDashboardViewModel,
        theme: ReaderThemeV2
    ) {
        self.viewModel = viewModel
        self.theme = theme
    }

    // MARK: - Testing seams

    /// The hero's formatted duration string — what the user sees as the
    /// total. When a Custom range is active, the hero shows
    /// `customRangeBreakdown.totalSeconds`; otherwise the enum-window
    /// total. Zero when the snapshot is nil.
    var heroDurationTextForTesting: String {
        let totalSeconds: Int
        if viewModel.customRange != nil {
            totalSeconds = viewModel.snapshot?.customRangeBreakdown?.totalSeconds ?? 0
        } else {
            totalSeconds = viewModel.snapshot?.total(for: viewModel.activeWindow).totalSeconds ?? 0
        }
        return ReadingTimeFormatter.formatDuration(totalSeconds: totalSeconds)
    }

    /// Simulate a pill tap on the time-window bar.
    func selectWindowForTesting(_ window: ReadingStatsWindow) {
        Task { await viewModel.selectWindow(window) }
    }

    /// Simulate a header tap on the per-book table.
    func selectSortForTesting(_ newSort: ReadingDashboardSort) {
        Task { await viewModel.selectSort(newSort) }
    }

    /// Simulate a Custom-pill tap — the view's bar wiring sets
    /// `isCustomPickerPresented = true`. WI-6b feature #58.
    func selectCustomForTesting() {
        viewModel.isCustomPickerPresented = true
    }

    /// Apply a custom range as if the picker's Apply button were tapped.
    /// Used by WI-6b tests; the production path routes through the picker
    /// view's `onApply` closure.
    func applyCustomRangeForTesting(_ range: ReadingStatsCustomRange) {
        Task { await viewModel.applyCustomRange(range) }
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            StatsTimeWindowBar(
                theme: theme,
                value: viewModel.activeWindow,
                customRange: viewModel.customRange,
                onChange: { window in
                    Task { await viewModel.selectWindow(window) }
                },
                onCustomTap: { viewModel.isCustomPickerPresented = true }
            )
            ScrollView {
                VStack(spacing: DSSpacing.lg) {
                    summaryCard
                    StatsPerBookTable(
                        theme: theme,
                        rows: viewModel.snapshot?.perBook ?? [],
                        sort: viewModel.sort,
                        onSort: { newSort in
                            Task { await viewModel.selectSort(newSort) }
                        }
                    )
                }
                .padding(DSSpacing.lg)
            }
        }
        .yueduSettingsSurface()
        .navigationTitle(Self.sheetTitle)
        .toolbarTitleDisplayMode(.inline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readingStatsDetailsView")
        .task {
            // Load the initial snapshot when the page first appears. The
            // VM idempotently re-runs the aggregator on each load() call.
            if viewModel.snapshot == nil && viewModel.errorMessage == nil {
                await viewModel.load()
            }
        }
        .sheet(isPresented: Binding(
            get: { viewModel.isCustomPickerPresented },
            set: { viewModel.isCustomPickerPresented = $0 }
        )) {
            StatsCustomRangePicker(
                theme: theme,
                existingRange: viewModel.customRange,
                onApply: { range in
                    viewModel.isCustomPickerPresented = false
                    Task { await viewModel.applyCustomRange(range) }
                },
                onAllTimeSelected: {
                    viewModel.isCustomPickerPresented = false
                    Task { await viewModel.selectWindow(.allTime) }
                },
                onCancel: { viewModel.isCustomPickerPresented = false }
            )
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: "clock.fill")
                    .foregroundStyle(DSColor.accent)
                    .accessibilityHidden(true)
                Text("Reading time, \(activeSublabel)")
                    .foregroundStyle(DSColor.textSecondary)
            }
            .font(DSFont.caption)
            Text(heroDurationTextForTesting)
                .font(DSFont.headline)
                .foregroundStyle(DSColor.textPrimary)
                .accessibilityIdentifier("readingDashboardHeroTotal")
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityIdentifier("readingDashboardError")
            }
        }
        .yueduSettingsCard()
    }

    /// The active window's label or, for a custom range, its summary (`May 1 – May 15`).
    private var activeSublabel: String {
        if let range = viewModel.customRange {
            let summary = range.summaryLabel(calendar: .current)
            return summary.isEmpty ? String(localized: "custom range") : summary.lowercased()
        }
        return viewModel.activeWindow.label.lowercased()
    }
}
