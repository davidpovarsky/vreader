// Purpose: Feature #56 WI-9 — engine strip, preview strip, and the
// section label helper for `BilingualSetupSheet`. Split out so the
// parent file stays under the ~300-line per-file budget (rule 50 §9).
//
// Design source:
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-bilingual.jsx`
//   — `BilingualSetupSheet`'s "Translation engine" strip + the
//     `BilingualPreview` sample row (~157–193 in the JSX).
//
// @coordinates-with: BilingualSetupSheet.swift, BilingualLanguage.swift,
//   ReaderThemeV2.swift

import SwiftUI

extension BilingualSetupSheet {

    // MARK: - Preview strip

    /// Sample paragraph + translation row mirroring the design's
    /// `BilingualPreview`. Re-rendered when the user picks a new
    /// target language so the preview tracks the choice.
    var previewSection: some View {
        BilingualSetupPreview(theme: theme, languageKey: state.languageKey)
    }

    // MARK: - Engine strip

    var engineSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            BilingualSectionLabel(theme: theme, text: String(localized: "Translation engine"))
            HStack(spacing: 12) {
                engineAvatar
                VStack(alignment: .leading, spacing: 1) {
                    Text(engineDescriptor.displayTitle)
                        .readrSans(13.5, weight: .semibold)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                    Text(engineDescriptor.displaySubtitle)
                        .readrSans(11.5)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onOpenSettings) {
                    Text(Self.engineButtonLabel(aiConfigured: engineDescriptor.configured))
                        .readrSans(11.5, weight: .semibold)
                        .foregroundStyle(engineDescriptor.configured
                            ? ReadrPalette(theme: theme).ink
                            : ReadrPalette(theme: theme).onIris)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(
                                engineDescriptor.configured
                                    ? ReadrPalette(theme: theme).paper
                                    : ReadrPalette(theme: theme).iris
                            )
                        )
                        .frame(minHeight: ReadrDesign.minimumTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bilingualEngineButton")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(engineStripBackground)
        }
    }

    private var engineAvatar: some View {
        Text(ReadrDesign.aiGlyph)
            .readrSans(18)
            .foregroundStyle(engineDescriptor.configured ? ReadrPalette(theme: theme).iris : ReadrPalette(theme: theme).muted)
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var engineStripBackground: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(
                engineDescriptor.configured
                    ? ReadrPalette(theme: theme).line
                    : ReadrPalette(theme: theme).iris.opacity(0.33),
                lineWidth: 0.5
            )
            .background(
                RoundedRectangle(cornerRadius: 12).fill(
                    engineDescriptor.configured
                        ? ReadrPalette(theme: theme).paper
                        : ReadrPalette(theme: theme).iris.opacity(0.06)
                )
            )
    }
}

// MARK: - Section label helper

/// Small-caps section label drawn above each setup-sheet section,
/// matching the design's `SectionLabel` in `vreader-bilingual.jsx`.
struct BilingualSectionLabel: View {
    let theme: ReaderThemeV2
    let text: String

    var body: some View {
        Text(text.uppercased())
            .readrSans(11, weight: .semibold, relativeTo: .caption)
            .tracking(1.5)
            .foregroundStyle(ReadrPalette(theme: theme).muted)
    }
}

// MARK: - Preview strip

/// Sample English source + per-language translation pair used as the
/// design's `BilingualPreview` row. Strings mirror the JSX bundle's
/// sample so the SwiftUI preview matches the documented visual.
struct BilingualSetupPreview: View {
    @ScaledMetric(relativeTo: .body) private var translatedFontSize: CGFloat = 13

    let theme: ReaderThemeV2
    let languageKey: String

    /// English source — `vreader-bilingual.jsx` Pride-and-Prejudice
    /// opening line.
    private static let englishSource = "It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife."

    /// Per-language translations — pinned to the design bundle's
    /// `BilingualPreview.samples`. A language not in this map (a
    /// future addition that landed before the design strings catch
    /// up) falls back to the Chinese sample.
    private static let translations: [String: String] = [
        "Chinese":  "凡是有钱的单身汉，总想娶位太太，这已经成了一条举世公认的真理。",
        "Japanese": "相当な財産を持っている独身の男性は妻を欲しがっているに違いない、というのは世間一般に認められた真理である。",
        "Korean":   "재산이 많은 독신 남성에게 아내가 필요하다는 것은 누구나 인정하는 진리이다.",
        "Spanish":  "Es una verdad universalmente reconocida que un hombre soltero en posesión de una buena fortuna necesita una esposa.",
        "French":   "C'est une vérité universellement reconnue qu'un homme célibataire possédant une bonne fortune doit avoir besoin d'une épouse.",
        "German":   "Es ist eine allgemein anerkannte Wahrheit, dass ein lediger Mann im Besitz eines schönen Vermögens nach einer Frau verlangen muss.",
        "Italian":  "È una verità universalmente riconosciuta che uno scapolo in possesso di un buon patrimonio debba volere una moglie.",
        "Arabic":   "إنها حقيقة معترف بها عالميًا أن الرجل الأعزب الذي يملك ثروة جيدة لا بد أن يكون بحاجة إلى زوجة.",
        "Russian":  "Общеизвестно, что холостой мужчина, обладающий приличным состоянием, должен иметь желание жениться.",
    ]

    var body: some View {
        let resolved = BilingualLanguage.findOrDefault(key: languageKey)
        let sample = Self.translations[resolved.key] ?? Self.translations["Chinese"] ?? ""
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.englishSource)
                .readrSerif(14)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .lineSpacing(6)
            HStack(spacing: 0) {
                Rectangle()
                    .fill(ReadrPalette(theme: theme).iris.opacity(0.55))
                    .frame(width: 2)
                Text(sample)
                    .font(.system(size: translatedFontSize,
                                  design: resolved.script == .latin ? .default : .serif))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .lineSpacing(3)
                    .multilineTextAlignment(resolved.script == .rtl ? .trailing : .leading)
                    .environment(\.layoutDirection, resolved.script == .rtl ? .rightToLeft : .leftToRight)
                    .padding(.leading, 12)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(ReadrPalette(theme: theme).paper)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(ReadrPalette(theme: theme).line, lineWidth: 0.5)
                )
        )
        .accessibilityIdentifier("bilingualSetupPreview")
    }
}
