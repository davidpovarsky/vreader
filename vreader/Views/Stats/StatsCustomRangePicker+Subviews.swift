// Subviews of `StatsCustomRangePicker`: date chips, presets, month grid and summary.
// Upstream has no custom range, so these use its plain cards, chips and system colours.

import SwiftUI

extension StatsCustomRangePicker {

    // MARK: - Date chip row

    var dateChipRow: some View {
        HStack(spacing: DSSpacing.sm) {
            dateChip(label: String(localized: "START"), value: state.start,
                     active: state.phase == .empty || state.phase == .pickingEnd)
            Image(systemName: "arrow.forward")
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .accessibilityHidden(true)
            dateChip(label: String(localized: "END"), value: state.end,
                     active: state.phase == .pickingEnd && state.start != nil)
        }
    }

    func dateChip(label: String, value: Date?, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(label)
                .font(DSFont.caption)
                .foregroundStyle(active ? DSColor.accent : DSColor.textSecondary)
            Text(value.map { formatChip($0) } ?? String(localized: "Select"))
                .font(DSFont.headline)
                .foregroundStyle(value == nil ? DSColor.textSecondary : DSColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .yueduSettingsCard()
        .overlay {
            if active {
                RoundedRectangle(cornerRadius: DSRadius.lg)
                    .strokeBorder(DSColor.accent, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Preset rail

    var presetRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.sm) {
                ForEach(StatsCustomRangePreset.allCases, id: \.self) { preset in
                    DSChip(title: preset.label, isSelected: false) { applyPreset(preset) }
                        .accessibilityIdentifier("statsCustomRangePreset-\(preset.rawValue)")
                }
            }
            .padding(.horizontal, DSSpacing.lg)
        }
    }

    // MARK: - Month header + grid

    var monthHeader: some View {
        HStack {
            monthButton("chevron.backward", delta: -1)
                .accessibilityIdentifier("statsCustomRangePickerPrevMonth")
            Spacer()
            Text(monthHeaderTitle)
                .font(DSFont.headline)
                .foregroundStyle(DSColor.textPrimary)
            Spacer()
            monthButton("chevron.forward", delta: 1)
                .disabled(!canStepForward)
                .accessibilityIdentifier("statsCustomRangePickerNextMonth")
        }
    }

    private func monthButton(_ symbol: String, delta: Int) -> some View {
        Button { stepMonth(delta) } label: {
            Image(systemName: symbol)
                .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    /// Column headers, Monday first.
    private static let weekdayInitials: [LocalizedStringKey] = [
        "stats.weekday.monday",
        "stats.weekday.tuesday",
        "stats.weekday.wednesday",
        "stats.weekday.thursday",
        "stats.weekday.friday",
        "stats.weekday.saturday",
        "stats.weekday.sunday",
    ]

    var monthGrid: some View {
        let cells = StatsCustomRangeMonthGrid.cells(
            forYear: viewYear, month: viewMonth, calendar: calendar
        )
        return VStack(spacing: DSSpacing.xs) {
            HStack(spacing: 0) {
                ForEach(Self.weekdayInitials.indices, id: \.self) { index in
                    Text(Self.weekdayInitials[index])
                        .font(DSFont.caption2)
                        .foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7),
                spacing: DSSpacing.xxs
            ) {
                ForEach(cells.indices, id: \.self) { idx in
                    if let day = cells[idx] {
                        dayCell(day: day)
                    } else {
                        Color.clear.frame(height: DSLayout.minimumTapTarget)
                    }
                }
            }
        }
    }

    func dayCell(day: Int) -> some View {
        let date = dateFor(day: day)
        let inRange = dateIsInRange(date)
        let isStart = state.start.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let isEnd = state.end.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let isToday = calendar.isDate(today, inSameDayAs: date)
        let isFuture = date > calendar.startOfDay(for: today)
        return Button(action: { tapDay(day: day) }) {
            ZStack {
                if isStart || isEnd {
                    Circle().fill(DSColor.accent)
                        .padding(DSSpacing.xxs)
                } else if inRange {
                    Rectangle().fill(DSColor.accent.opacity(0.15))
                }
                Text("\(day)")
                    .font(DSFont.subheadline.weight(isStart || isEnd ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(dayColor(isStart: isStart, isEnd: isEnd, isToday: isToday))
            }
            .frame(maxWidth: .infinity)
            .frame(height: DSLayout.minimumTapTarget)
            .contentShape(Rectangle())
            .opacity(isFuture ? 0.32 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityIdentifier("statsCustomRangePickerDay-\(viewYear)-\(viewMonth)-\(day)")
    }

    // MARK: - Summary footer

    var summaryBar: some View {
        Text(summaryText)
            .yueduSettingsFooter()
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("statsCustomRangePickerSummary")
    }

    private var summaryText: String {
        switch state.phase {
        case .empty:      return String(localized: "Pick a start date to begin.")
        case .pickingEnd: return String(localized: "Pick an end date.")
        case .ready:
            guard let range = state.applyRange() else { return "" }
            let dc = range.dayCount(calendar: calendar)
            return String(localized: "\(dc) days")
        case .allTime:    return String(localized: "All time selected — applying enum window.")
        }
    }
}
