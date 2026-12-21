// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// The diagnostics filters: a level row with counts and a category row, both drawn with
// upstream's filter chips (DSChip) and scrolling, so translated labels are never squeezed.

import SwiftUI

/// The two filter rows of the diagnostics form.
struct DiagnosticsFilterBar: View {
    @Bindable var viewModel: DiagnosticsLogViewModel

    var body: some View {
        chipRow {
            ForEach(DiagnosticsLevelFilter.allCases, id: \.self) { filter in
                chip(
                    filter.label,
                    detail: viewModel.count(for: filter).formatted(),
                    isSelected: viewModel.levelFilter == filter
                ) { viewModel.levelFilter = filter }
            }
        }
        chipRow {
            chip(String(localized: "All"), isSelected: viewModel.categoryFilter == nil) {
                viewModel.categoryFilter = nil
            }
            ForEach(viewModel.categories, id: \.self) { category in
                chip(category, isSelected: viewModel.categoryFilter == category) {
                    viewModel.categoryFilter = category
                }
            }
        }
    }

    private func chipRow<Chips: View>(@ViewBuilder _ chips: () -> Chips) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.sm) { chips() }
                .padding(.horizontal, DSSpacing.lg)
        }
        .listRowInsets(EdgeInsets())
    }

    private func chip(
        _ label: String,
        detail: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        DSChip(title: label, isSelected: isSelected, detail: detail, onCard: true, action: action)
            .accessibilityIdentifier("diagnosticsChip_\(label)")
    }
}
