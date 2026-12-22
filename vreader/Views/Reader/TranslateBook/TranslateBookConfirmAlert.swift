// Purpose: Feature #56 WI-14 — the iOS-style confirmation alert shown
// when the user taps "Translate entire book…". Body shows the chapter
// count + a (currently coarse) cost / token / time estimate, plus a
// "Change provider" mini-row.
//
// Pinned to `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`
// (`TranslateBookConfirmAlert`).
//
// @coordinates-with: BookTranslationViewModel.swift,
//   BookTranslationProgress.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`

#if canImport(UIKit)
import SwiftUI

/// The confirm alert for global book translation — chapter count +
/// estimate + change-provider + Cancel/Translate buttons.
struct TranslateBookConfirmAlert: View {

    /// The book whose chapters will be translated. Used for the
    /// italicized title in the body copy.
    let bookTitle: String
    /// The unit count from `BookTranslationCoordinator.estimate(...)`.
    let unitCount: Int
    /// Rough input-token estimate from `BookTranslationEstimate`; `nil`
    /// when the coordinator could not sample enough text to produce one.
    let approximateInputTokens: Int?
    /// The current provider label (e.g. "Claude \u{00b7} Sonnet 4.5").
    let providerLabel: String
    /// The language key the book is translated into, which the user may change here.
    @Binding var targetLanguage: String
    let theme: ReaderThemeV2

    /// User tapped "Change…" — host pushes the provider picker.
    let onChangeProvider: () -> Void
    /// User tapped "Not now" — VM dismisses the alert.
    let onCancel: () -> Void
    /// User confirmed "Translate" — VM starts the coordinator job.
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture(perform: onCancel)
            VStack(spacing: 0) {
                heading
                Divider().overlay(ReadrPalette(theme: theme).line)
                providerRow
                Divider().overlay(ReadrPalette(theme: theme).line)
                languageRow
                Divider().overlay(ReadrPalette(theme: theme).line)
                buttons
            }
            .frame(maxWidth: 340)
            .background(alertBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.40), radius: 25, y: 16)
            .padding(18)
        }
        .accessibilityIdentifier("translateBookConfirmAlert")
    }

    /// "Translate the whole book?" + body copy with chapter count.
    private var heading: some View {
        VStack(spacing: 8) {
            Text("Translate the whole book?")
                .readrSerif(20, weight: .semibold, relativeTo: .title3)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .multilineTextAlignment(.center)
            VStack(spacing: 0) {
                Text(bodyAttributed)
                    .readrSans(12.5)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }

    /// AttributedString with the italicized title + bolded chapter
    /// count + the optional token estimate.
    private var bodyAttributed: AttributedString {
        let ink = ReadrPalette(theme: theme).ink
        let chapters = String(localized: "\(unitCount) chapters")
        var attr = AttributedString(String(
            localized: "\(bookTitle) has \(chapters). This will send every chapter to your AI provider."))
        if let range = attr.range(of: chapters, options: .backwards) {
            attr[range].inlinePresentationIntent = .stronglyEmphasized
            attr[range].foregroundColor = ink
        }
        if let range = attr.range(of: bookTitle) {
            attr[range].inlinePresentationIntent = .emphasized
            attr[range].foregroundColor = ink
        }
        attr.append(AttributedString(" "))
        if let tokens = approximateInputTokens, tokens > 0 {
            let count = Self.formatTokens(tokens)
            var cost = AttributedString(String(
                localized: "Approximately \(count) input tokens — actual cost depends on your provider's pricing."))
            if let range = cost.range(of: count) {
                cost[range].inlinePresentationIntent = .stronglyEmphasized
                cost[range].foregroundColor = ink
            }
            attr.append(cost)
        } else {
            attr.append(AttributedString(String(localized: "Cost depends on your provider's pricing.")))
        }
        return attr
    }

    /// Localized number formatting with thousands separators —
    /// "1,234,567" reads more honestly than "1234567" at a glance.
    private static func formatTokens(_ tokens: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: tokens))
            ?? String(tokens)
    }

    /// "Provider · {label}" mini-row with a "Change…" CTA.
    private var providerRow: some View {
        Button(action: onChangeProvider) {
            HStack(spacing: 10) {
                Text(ReadrDesign.aiGlyph)
                    .readrSans(14)
                    .foregroundStyle(ReadrPalette(theme: theme).iris)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Provider")
                        .readrSans(12, weight: .medium)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                    Text(providerLabel)
                        .readrSans(13.5, weight: .semibold)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                }
                Spacer(minLength: 0)
                Text("Change\u{2026}")
                    .readrSans(12, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).iris)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("translateBookConfirmAlertChangeProvider")
    }

    /// "Language · {name}" with the bilingual languages, and the app's own when it is not one.
    private var languageRow: some View {
        Menu {
            Picker(selection: $targetLanguage) {
                ForEach(BookTranslationLanguage.options(including: targetLanguage), id: \.self) { key in
                    Text(verbatim: BookTranslationLanguage.displayName(forKey: key)).tag(key)
                }
            } label: { Text("Language") }
        } label: {
            HStack(spacing: 10) {
                Text("Language")
                    .readrSans(12, weight: .medium)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                Spacer(minLength: 0)
                Text(verbatim: BookTranslationLanguage.displayName(forKey: targetLanguage))
                    .readrSans(13.5, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ReadrPalette(theme: theme).iris)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("translateBookConfirmAlertLanguage")
    }

    /// "Not now" / "Translate" twin-button row — design pairing.
    private var buttons: some View {
        HStack(spacing: 0) {
            Button("Not now", action: onCancel)
                .readrSans(15)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .accessibilityIdentifier("translateBookConfirmAlertCancel")
            Rectangle()
                .fill(ReadrPalette(theme: theme).line)
                .frame(width: 0.5)
            Button("Translate", action: onConfirm)
                .readrSans(15, weight: .bold)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .accessibilityIdentifier("translateBookConfirmAlertConfirm")
        }
    }

    /// Alert surface fill — design `t.isDark ? '#2a2724' : '#fcf8f0'`.
    private var alertBackground: Color {
        ReadrPalette(theme: theme).paper
    }
}
#endif
