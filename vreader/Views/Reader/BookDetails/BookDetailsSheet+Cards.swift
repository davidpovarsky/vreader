// Purpose: Card rendering helpers extracted from `BookDetailsSheet.swift`
// to keep that file under the rule-50 ~300-line guideline (feature #56
// WI-14's `translateBookViewModel` + `translateBookTextProvider` props
// pushed it over). The metadata card, actions card, and section
// scaffolding are pure presentation — no state of their own — so they
// move as-is without behavior change.
//
// @coordinates-with: BookDetailsSheet.swift, BookDetailsMetadataRow.swift,
//   BookDetailsActionRow.swift, TranslateBookActionRow.swift,
//   ReaderThemeV2.swift

#if canImport(UIKit)
import SwiftUI

extension BookDetailsSheet {

    // MARK: - Cards

    /// The Metadata card body — rows separated by hairline dividers.
    @ViewBuilder
    var metadataCard: some View {
        let rows = metadataRows
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            BookDetailsMetadataRow(model: row, theme: theme, onAccessory: {
                if let accessory = row.accessory { handleAccessory(accessory) }
            })
            if index < rows.count - 1 {
                rowDivider
            }
        }
    }

    /// Feature #101 WI-2b: the Reading time card body — the three
    /// designed rows (`RTBookDetailsRows`) separated by hairline dividers.
    @ViewBuilder
    var readingTimeCard: some View {
        let rows = readingTimeRows
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            BookReadingTimeRow(model: row, theme: theme)
            if index < rows.count - 1 {
                rowDivider
            }
        }
    }

    /// The Actions card body — rows separated by hairline dividers.
    /// The `.translateBook` row is rendered through `TranslateBookActionRow`
    /// (status-aware icon + sublabel) rather than the generic
    /// `BookDetailsActionRow` — the design specifies a richer state per
    /// progress phase.
    @ViewBuilder
    var actionCard: some View {
        let rows = actionRows
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            if row.kind == .translateBook, let vm = translateBookViewModel {
                TranslateBookActionRow(
                    progress: vm.progress,
                    targetLanguageLabel: BookTranslationLanguage.displayName(forKey: translateBookTargetLanguage),
                    theme: theme,
                    onTap: { handleAction(.translateBook) })
            } else {
                BookDetailsActionRow(model: row, theme: theme, onTap: {
                    handleAction(row.kind)
                })
            }
            if index < rows.count - 1 {
                rowDivider
            }
        }
    }

    // MARK: - Section scaffolding

    /// A labelled section: an uppercase tracked label above a rounded
    /// card using Readr's caption typography and 12pt radius.
    @ViewBuilder
    func section(
        label: String, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label.uppercased())
                .readrSans(11, weight: .semibold, relativeTo: .caption2)
                .tracking(1.5)
                .foregroundStyle(palette.muted)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content() }
                .background(cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A fine divider between the existing metadata and action rows.
    var rowDivider: some View {
        palette.line.frame(height: 1)
    }

    /// Readr's elevated surface adapted to the selected reader theme.
    var cardBackground: Color {
        palette.elevated
    }
}
#endif
