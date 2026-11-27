// Purpose: Feature #61 WI-3 — one row of the Book Details sheet's
// Actions card: a leading icon chip, a label with an optional
// secondary line, and a trailing chevron. Readr presentation leaves the
// existing cover / share / export / translation actions intact.
//
// @coordinates-with: BookDetailsSheet.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-book-details.jsx`

#if canImport(UIKit)
import SwiftUI

/// One action row in the reader Book Details sheet.
struct BookDetailsActionRow: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    /// An action row's data — one element of the design's `ActionList`
    /// `actions` array. A value type so `BookDetailsSheet.actionRows`
    /// (which composes them) is unit-testable.
    struct Model: Equatable, Identifiable {

        /// Which book-scoped action the row triggers.
        enum Kind: String, Equatable {
            /// Replace (or add) the book's custom cover.
            case cover
            /// Share the book file.
            case share
            /// Export the book's annotations.
            case exportAnnotations
            /// Feature #56 WI-14 — translate every chapter through the
            /// active AI provider and cache the results to disk.
            case translateBook
        }

        /// Stable identity — one row per kind.
        var id: String { kind.rawValue }
        let kind: Kind
        /// SF Symbol for the leading icon chip.
        let systemImage: String
        /// Primary label.
        let label: String
        /// Optional secondary line under the label.
        let sublabel: String?
    }

    let model: Model
    let theme: ReaderThemeV2
    /// Invoked when the row is tapped.
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                iconChip
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.label)
                        .readrSans(14, weight: .medium, relativeTo: .body)
                        .foregroundStyle(palette.ink)
                        .lineLimit(2)
                    if let sublabel = model.sublabel {
                        Text(sublabel)
                            .readrSans(11, relativeTo: .caption)
                            .foregroundStyle(palette.muted)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bookDetailsAction_\(model.kind.rawValue)")
    }

    /// Neutral navigation glyph; AI status uses its own dedicated row.
    private var iconChip: some View {
        Image(systemName: model.systemImage)
            .font(.system(size: 16, weight: .regular))
            .foregroundStyle(palette.ink)
            .frame(width: 28, height: 28)
    }
}
#endif
