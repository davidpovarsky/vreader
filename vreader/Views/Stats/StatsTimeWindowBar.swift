// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// The period filter of the reading statistics. Upstream's Features/Stats/ReadingStatsView.swift
// has four periods in a segmented picker; the host has seven and a custom range, so they are
// upstream's filter chips (DSChip) in a scrolling row, which also keeps long labels whole.
//
// Every tap calls back, on the active chip too: the custom chip reopens its picker.

import SwiftUI

/// One chip per `ReadingStatsWindow` + a trailing Custom chip.
struct StatsTimeWindowBar: View {

    private let value: ReadingStatsWindow
    /// The applied custom range, or nil when no Custom range is active.
    private let customRange: ReadingStatsCustomRange?
    private let onChange: (ReadingStatsWindow) -> Void
    private let onCustomTap: () -> Void

    /// `theme` is accepted for existing callers; the system palette draws the bar.
    init(
        theme: ReaderThemeV2,
        value: ReadingStatsWindow,
        customRange: ReadingStatsCustomRange? = nil,
        onChange: @escaping (ReadingStatsWindow) -> Void,
        onCustomTap: @escaping () -> Void = {}
    ) {
        self.value = value
        self.customRange = customRange
        self.onChange = onChange
        self.onCustomTap = onCustomTap
    }

    // MARK: - Testing seams

    /// The enum windows the bar renders, in order (the Custom chip follows them).
    var windowsForTesting: [ReadingStatsWindow] { ReadingStatsWindow.allCases }

    /// Always false while a custom range is active: only the Custom chip is then.
    func isPillActiveForTesting(_ window: ReadingStatsWindow) -> Bool { isActive(window) }

    var isCustomPillActiveForTesting: Bool { customRange != nil }

    /// "Custom", or "Custom · <summary>" while a range is applied.
    func customPillLabelForTesting(calendar: Calendar = .current) -> String {
        guard let range = customRange else { return String(localized: "Custom") }
        let label = range.summaryLabel(calendar: calendar)
        return label.isEmpty ? String(localized: "Custom") : String(localized: "Custom · \(label)")
    }

    func selectWindowForTesting(_ window: ReadingStatsWindow) { onChange(window) }

    func selectCustomForTesting() { onCustomTap() }

    // MARK: - Body

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.sm) {
                ForEach(ReadingStatsWindow.allCases) { window in
                    DSChip(title: window.label, isSelected: isActive(window)) { onChange(window) }
                        .accessibilityIdentifier("statsTimeWindowPill-\(window.rawValue)")
                }
                customChip
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.xs)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("statsTimeWindowBar")
    }

    private func isActive(_ window: ReadingStatsWindow) -> Bool {
        customRange == nil && window == value
    }

    private var customChip: some View {
        let summary = customRange?.summaryLabel(calendar: .current) ?? ""
        return DSChip(
            title: String(localized: "Custom"),
            isSelected: customRange != nil,
            systemImage: "slider.horizontal.3",
            detail: summary.isEmpty ? nil : summary,
            action: onCustomTap
        )
        .accessibilityLabel(summary.isEmpty ? Text("Custom range") : Text("Custom range, \(summary)"))
        .accessibilityIdentifier("statsTimeWindowPill-custom")
    }
}
