// Purpose: Feature #64 WI-4 — `HighlightPopoverDeleteConfirm`, the inline
// delete-confirmation sub-state of the unified highlight-action popover.
//
// Replaces the color + action rows in place when the card's `mode` is
// `.confirmingDelete`. Split into its own file from
// `HighlightActionCardSubviews.swift` to keep both files under the ~300-line
// guideline.
//
// Uses Readr typography and rule weights; destructive semantics are retained.
//
// @coordinates-with: HighlightActionCardView.swift, HighlightActionCardSubviews.swift,
//   HighlightPopoverAction.swift, ReaderThemeV2.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

/// Inline delete-confirmation — replaces the color + action rows.
struct HighlightPopoverDeleteConfirm: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let theme: ReaderThemeV2
    let onAction: (HighlightPopoverAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Delete this highlight?")
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                Text("The color, the note, and the underline come off the page. Can't be undone.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Button { onAction(.cancelEdit) } label: {
                    Text("Cancel").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("highlightPopoverCancelDelete")
                Button(role: .destructive) { onAction(.confirmDelete) } label: {
                    Text("Delete").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.danger)
                .accessibilityIdentifier("highlightPopoverConfirmDelete")
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 16)
    }
}
#endif
