// Purpose: Feature #56 WI-14 — the "Translate entire book…" action row
// for the Book Details sheet Actions card. Status-aware:
//   - idle      → "Pre-translate every chapter to {Chinese}"
//   - running   → spinner + "Translating to {Chinese} · {done}/{total} chapters"
//   - translated→ check + "Translated to {Chinese} · {total}/{total} chapters"
//   - paused    → "Paused at {done}/{total}" (failed phase, see VM)
//
// Pinned to the committed design bundle:
// `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`
// (`TranslateBookActionRow` — drop-in row for Book Details > Actions).
//
// @coordinates-with: BookTranslationViewModel.swift,
//   BookTranslationProgress.swift, BookDetailsActionRow.swift (mirrors
//   layout), ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`

#if canImport(UIKit)
import SwiftUI

/// One row in the Book Details Actions card — drives the global
/// translate-entire-book flow. Visual state mirrors the design's
/// `TranslateBookActionRow` (idle / running / translated / paused).
struct TranslateBookActionRow: View {

    /// The book's translate-book state (phase + counts). The row's
    /// label, sublabel, and leading icon all derive from this.
    let progress: BookTranslationProgress
    /// The target language label shown in the sublabel ("Chinese").
    let targetLanguageLabel: String
    let theme: ReaderThemeV2
    /// Invoked on tap. The host wires this to
    /// `BookTranslationViewModel.presentConfirm(...)`.
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                iconChip
                VStack(alignment: .leading, spacing: 2) {
                    Text("Translate entire book\u{2026}")
                        .readrSans(14.5, weight: .medium)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .lineLimit(1)
                    Text(sublabel)
                        .readrSans(11)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .readrSans(13, weight: .bold)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("translateBookActionRow")
    }

    /// The leading 28pt rounded icon chip — design `TranslateBookActionRow`'s
    /// status-aware icon (translate glyph idle, spinner running, check
    /// translated).
    private var iconChip: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(chipFill)
            .frame(width: 28, height: 28)
            .overlay { chipContent }
    }

    @ViewBuilder
    private var chipContent: some View {
        switch progress.phase {
        case .running:
            ProgressView()
                .progressViewStyle(.circular)
                .controlSize(.mini)
                .tint(ReadrPalette(theme: theme).iris)
        case .completed:
            Image(systemName: "checkmark")
                .readrSans(13, weight: .semibold)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
        default:
            Image(systemName: "character.bubble")
                .readrSans(14, weight: .regular)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
        }
    }

    /// Chip background — matches the design's accent-tinted backdrop with
    /// a green-leaning fill in the translated state.
    private var chipFill: Color {
        if progress.phase == .completed {
            return ReadrPalette(theme: theme).iris.opacity(0.10)
        }
        return ReadrPalette(theme: theme).iris.opacity(0.10)
    }

    /// Status-aware sublabel — pinned to the design's four-way switch.
    private var sublabel: String {
        switch progress.phase {
        case .running:
            return String(localized: "Translating to \(BilingualLanguage.displayName(forKey: targetLanguageLabel)) \u{00b7} \(progress.completed) of \(progress.total) chapters")
        case .completed:
            return String(localized: "Translated to \(BilingualLanguage.displayName(forKey: targetLanguageLabel)) \u{00b7} \(progress.completed) of \(progress.total) chapters")
        case .failed:
            return String(localized: "Paused at \(progress.completed) of \(progress.total)")
        case .cancelled:
            return String(localized: "Cancelled \u{00b7} \(progress.completed) of \(progress.total) chapters cached")
        case .idle:
            return String(localized: "Pre-translate every chapter to \(BilingualLanguage.displayName(forKey: targetLanguageLabel))")
        }
    }
}
#endif
