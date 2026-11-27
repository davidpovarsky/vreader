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

    private var dangerColor: Color {
        Color(theme.isDark
            ? UIColor(red: 0.91, green: 0.56, blue: 0.56, alpha: 1)
            : UIColor(red: 0.66, green: 0.23, blue: 0.23, alpha: 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Delete this highlight?")
                .readrSans(13, weight: .medium, relativeTo: .callout)
                .foregroundColor(palette.ink)
                .padding(.bottom, 4)
            Text("The color, the note, and the underline come off the page. Can't be undone.")
                .readrSans(11.5, relativeTo: .caption)
                .foregroundColor(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 10)
            HStack(spacing: 8) {
                Button {
                    onAction(.cancelEdit)
                } label: {
                    Text("Cancel")
                        .readrSans(13, weight: .medium, relativeTo: .callout)
                        .foregroundColor(palette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .frame(minHeight: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(palette.line, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("highlightPopoverCancelDelete")
                Button {
                    onAction(.confirmDelete)
                } label: {
                    Text("Delete")
                        .readrSans(13, weight: .semibold, relativeTo: .callout)
                        .foregroundColor(theme.isDark ? palette.paper : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 8).fill(dangerColor))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("highlightPopoverConfirmDelete")
            }
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 14, trailing: 14))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.line)
                .frame(height: 1)
        }
    }
}
#endif
