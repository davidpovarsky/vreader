// Purpose: Feature #61 WI-3 — one row of the Book Details sheet's
// Metadata card: a fixed-width label, a monospaced value, and an
// optional trailing mini-action (copy the fingerprint / reveal the
// file location). Readr typography preserves the same row data and actions.
//
// @coordinates-with: BookDetailsSheet.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-book-details.jsx`

#if canImport(UIKit)
import SwiftUI

/// One metadata row in the reader Book Details sheet.
struct BookDetailsMetadataRow: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    /// A metadata row's data — one element of the design's `MetaList`
    /// `rows` array. A value type so `BookDetailsSheet.metadataRows`
    /// (which composes them) is unit-testable.
    struct Model: Equatable, Identifiable {

        /// A trailing mini-action a row can carry.
        enum Accessory: Equatable {
            /// Copy the full value to the pasteboard — the Fingerprint row.
            case copy
            /// Reveal / share the file — the Location row.
            case reveal

            /// SF Symbol for the mini-button glyph.
            var systemImage: String {
                switch self {
                case .copy:   return "doc.on.doc"
                case .reveal: return "arrow.up.forward"
                }
            }

            /// VoiceOver label for the mini-button.
            var accessibilityLabel: String {
                switch self {
                case .copy:   return String(localized: "Copy fingerprint")
                case .reveal: return String(localized: "Reveal file location")
                }
            }
        }

        /// Stable identity — row labels are unique within the card.
        var id: String { label }
        /// Fixed-width leading label ("Format", "Size", …).
        let label: String
        /// The monospaced value text.
        let value: String
        /// Trailing mini-action, or `nil` for a plain display row.
        let accessory: Accessory?
    }

    let model: Model
    let theme: ReaderThemeV2
    /// Invoked when the trailing mini-action is tapped.
    let onAccessory: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(model.label)
                .readrSans(12, weight: .medium, relativeTo: .caption)
                .foregroundStyle(palette.muted)
                .frame(width: 96, alignment: .leading)

            Text(model.value)
                .readrSans(13.5, relativeTo: .callout).monospaced()
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let accessory = model.accessory {
                accessoryButton(accessory)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bookDetailsMetadataRow_\(model.label)")
    }

    /// A compact accessory glyph with a full 44pt target.
    private func accessoryButton(_ accessory: Model.Accessory) -> some View {
        Button(action: onAccessory) {
            Image(systemName: accessory.systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessory.accessibilityLabel)
        .accessibilityIdentifier("bookDetailsMetadataAccessory_\(model.label)")
    }
}
#endif
