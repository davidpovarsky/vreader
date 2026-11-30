// Purpose: Feature #64 WI-4 — the shared subviews of the unified
// highlight-action popover: meta row, excerpt strip, note region (reading /
// empty / editing), color row, action row, delete-confirmation.
//
// `HighlightActionCardView` (the outer shells — anchored card + bottom sheet)
// composes these. Split into their own file because `HighlightActionCardView`
// + these subviews together exceed the ~300-line guideline.
//
// Readr presentation: serif excerpt, fine rules, restrained controls.
//
// All subviews are purely presentational — every piece of state (`mode`,
// `noteDraft`, `pressedColor`) lives in the parent; user taps funnel through
// a single `(HighlightPopoverAction) -> Void` callback.
//
// @coordinates-with: HighlightActionCardView.swift, HighlightPopoverContent.swift,
//   HighlightPopoverMode.swift, HighlightPopoverAction.swift,
//   NamedHighlightColor.swift, ReaderThemeV2.swift, ReaderTypography.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

// MARK: - Swatch color resolution

/// Resolves a stored highlight color name to the popover's swatch `Color`.
/// The 4 named picker colors map to `NamedHighlightColor.hex`; any legacy /
/// unknown value (older hex, a future custom color) falls back to yellow —
/// mirroring `HighlightPaintColor` / `FoliateHighlightRenderer.foliateColor`.
enum HighlightPopoverSwatch {
    static func color(for storedName: String) -> Color {
        let named = NamedHighlightColor.from(storageString: storedName) ?? .yellow
        return Color(readerHexString: named.hex) ?? .yellow
    }
}

// MARK: - Meta row

/// Color swatch · "HIGHLIGHT" label · optional chapter/date · close ✕.
struct HighlightPopoverMetaRow: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let content: HighlightPopoverContent
    let theme: ReaderThemeV2
    let onDismiss: () -> Void

    private var metaText: String? {
        var parts: [String] = []
        if let chapter = content.chapter, !chapter.isEmpty { parts.append(chapter) }
        parts.append(Self.dateFormatter.string(from: content.createdAt))
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(HighlightPopoverSwatch.color(for: content.colorName))
                .frame(width: 9, height: 9)
            Text("Highlight")
                .readrSans(10.5, weight: .semibold, relativeTo: .caption2)
                .tracking(1.2)
                .textCase(.uppercase)
                .foregroundColor(palette.muted)
            if let metaText {
                Text("· \(metaText)")
                    .readrSans(11, relativeTo: .caption)
                    .foregroundColor(palette.muted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(palette.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
            .accessibilityIdentifier("highlightPopoverClose")
        }
        .padding(EdgeInsets(top: 4, leading: 14, bottom: 2, trailing: 6))
    }
}

// MARK: - Excerpt strip

/// The highlighted passage — serif, colored leading bar, 2-line clamp.
struct HighlightPopoverExcerpt: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let content: HighlightPopoverContent
    let theme: ReaderThemeV2

    var body: some View {
        if !content.highlightedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(HighlightPopoverSwatch.color(for: content.colorName))
                    .frame(width: 3)
                Text("\u{201C}\(content.highlightedText)\u{201D}")
                    .readrSerif(14.5, relativeTo: .callout)
                    .foregroundColor(palette.ink)
                    .lineSpacing(6)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("highlightPopoverExcerpt")
            }
            .padding(EdgeInsets(top: 0, leading: 14, bottom: 10, trailing: 14))
        }
    }
}

#endif
