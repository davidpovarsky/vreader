// The custom range sheet of the reading statistics. Upstream has no custom range, so this
// uses its plain cards, chips and icon toolbar buttons around the host's month grid.
// State lives in StatsCustomRangePickerState; subviews in the +Subviews file.

import SwiftUI

/// Presented as a sheet over the statistics.
struct StatsCustomRangePicker: View {

    // Internal to the +Subviews extension; nothing outside the type reads
    // these directly.
    let today: Date
    let calendar: Calendar
    let onApply: (ReadingStatsCustomRange) -> Void
    let onAllTimeSelected: () -> Void
    let onCancel: () -> Void

    @State var state: StatsCustomRangePickerState
    @State var viewMonth: Int
    @State var viewYear: Int

    init(
        theme: ReaderThemeV2,
        existingRange: ReadingStatsCustomRange?,
        today: Date = Date(),
        calendar: Calendar = StatsCustomRangePicker.defaultCalendar(),
        onApply: @escaping (ReadingStatsCustomRange) -> Void,
        onAllTimeSelected: @escaping () -> Void = {},
        onCancel: @escaping () -> Void
    ) {
        self.today = today
        self.calendar = calendar
        self.onApply = onApply
        self.onAllTimeSelected = onAllTimeSelected
        self.onCancel = onCancel

        let initial = StatsCustomRangePickerState(
            today: today, calendar: calendar, existingRange: existingRange
        )
        _state = State(initialValue: initial)

        // Anchor the month view on the existing range's start day (if any) or
        // today. Re-materialize through the calendar so a saved range from
        // another timezone still anchors on the SAME calendar day.
        let anchorDay = existingRange?.startDate(calendar: calendar) ?? today
        let comps = calendar.dateComponents([.year, .month], from: anchorDay)
        _viewMonth = State(initialValue: comps.month ?? 1)
        _viewYear = State(initialValue: comps.year ?? 2026)
    }

    /// Monday-first calendar per the design — kept here so the View's default
    /// initializer matches what the picker state expects.
    static func defaultCalendar() -> Calendar {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return cal
    }

    // MARK: - Testing seam

    var pickerStateForTesting: StatsCustomRangePickerState { state }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DSSpacing.lg) {
                    dateChipRow
                        .padding(.horizontal, DSSpacing.lg)
                    presetRail
                    VStack(spacing: DSSpacing.md) {
                        monthHeader
                        monthGrid
                    }
                    .yueduSettingsCard()
                    .padding(.horizontal, DSSpacing.lg)
                    summaryBar
                        .padding(.horizontal, DSSpacing.lg)
                }
                .padding(.vertical, DSSpacing.lg)
            }
            .yueduSettingsSurface()
            .navigationTitle("Custom range")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Cancel")
                    .accessibilityIdentifier("statsCustomRangePickerCancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: applyTapped) {
                        Image(systemName: "checkmark")
                    }
                    .disabled(!state.canApply)
                    .accessibilityLabel("Apply")
                    .accessibilityIdentifier("statsCustomRangePickerApply")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("statsCustomRangePicker")
    }

    // MARK: - Actions

    func tapDay(day: Int) {
        state.pickDate(dateFor(day: day))
    }

    func applyTapped() {
        guard let range = state.applyRange() else { return }
        onApply(range)
    }

    func applyPreset(_ preset: StatsCustomRangePreset) {
        state.selectPreset(preset)
        switch state.phase {
        case .ready:
            if let start = state.start {
                let comps = calendar.dateComponents([.year, .month], from: start)
                viewYear = comps.year ?? viewYear
                viewMonth = comps.month ?? viewMonth
            }
        case .allTime:
            onAllTimeSelected()
        default:
            break
        }
    }

    func stepMonth(_ delta: Int) {
        var newMonth = viewMonth + delta
        var newYear = viewYear
        while newMonth > 12 { newMonth -= 12; newYear += 1 }
        while newMonth < 1  { newMonth += 12; newYear -= 1 }
        viewYear = newYear; viewMonth = newMonth
    }

    var canStepForward: Bool {
        let todayComps = calendar.dateComponents([.year, .month], from: today)
        guard let ty = todayComps.year, let tm = todayComps.month else { return true }
        if viewYear < ty { return true }
        if viewYear == ty && viewMonth < tm { return true }
        return false
    }

    // MARK: - Helpers

    var monthHeaderTitle: String {
        let names = [
            String(localized: "January"), String(localized: "February"), String(localized: "March"), String(localized: "April"), String(localized: "May"), String(localized: "June"),
            String(localized: "July"), String(localized: "August"), String(localized: "September"), String(localized: "October"), String(localized: "November"), String(localized: "December"),
        ]
        let safeIndex = max(1, min(12, viewMonth)) - 1
        return "\(names[safeIndex]) \(viewYear)"
    }

    func dateFor(day: Int) -> Date {
        var comps = DateComponents()
        comps.year = viewYear; comps.month = viewMonth; comps.day = day
        return calendar.date(from: comps) ?? today
    }

    func dateIsInRange(_ date: Date) -> Bool {
        guard let s = state.start, let e = state.end else { return false }
        let day = calendar.startOfDay(for: date)
        return day >= calendar.startOfDay(for: s) && day <= calendar.startOfDay(for: e)
    }

    func dayColor(isStart: Bool, isEnd: Bool, isToday: Bool) -> Color {
        if isStart || isEnd { return DSColor.textOnFixedFill }
        return isToday ? DSColor.accent : DSColor.textPrimary
    }

    func formatChip(_ date: Date) -> String {
        CalendarDay(date: date, calendar: calendar).shortMonthDayYearLabel()
    }
}
