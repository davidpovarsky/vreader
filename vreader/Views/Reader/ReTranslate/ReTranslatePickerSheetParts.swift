// Purpose: Feature #56 WI-15 — picker sub-views for the
// `ReTranslatePickerSheet`: provider list, model chips, style segmented
// control, "keep glossary" toggle row. Pure SwiftUI value views — theme
// driven, no async dependencies.
//
// @coordinates-with: ReTranslatePickerSheet.swift,
//   ChapterReTranslateViewModel.swift, ReaderThemeV2.swift,
//   dev-docs/designs/vreader-fidelity-v1/project/vreader-retranslate.jsx,
//   dev-docs/plans/20260519-feature-56-bilingual-reading.md (WI-15)

import SwiftUI

// MARK: - Section label

/// A small uppercased section header — matches the design's `SectionLabel`
/// component from `vreader-retranslate.jsx`. Kept private to this file
/// because the picker is its only consumer.
struct ReTranslateSectionLabel: View {
    let theme: ReaderThemeV2
    let text: String

    var body: some View {
        Text(text.uppercased())
            .readrSans(10.5, weight: .semibold)
            .tracking(0.6)
            .foregroundStyle(ReadrPalette(theme: theme).muted)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Model

/// The Hanlin model for this run. Tapping it opens Hanlin's own picker.
struct ReTranslateModelRow: View {
    let theme: ReaderThemeV2
    let name: String
    let onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReTranslateSectionLabel(theme: theme, text: String(localized: "Model"))
            Button(action: onChange) {
                HStack(spacing: 12) {
                    Text(verbatim: name)
                        .readrSerif(17, weight: .semibold, relativeTo: .headline)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .readrSans(14, weight: .semibold)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: ReadrDesign.minimumTarget)
                .background(
                    RoundedRectangle(cornerRadius: ReadrDesign.cardRadius)
                        .fill(ReadrPalette(theme: theme).paper)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("reTranslateModelRow")
        }
    }
}

// MARK: - Style segmented

/// Three-way segmented control for translation style. Matches the design's
/// `STYLES` triad: Literal / Natural / Literary.
struct ReTranslateStyleSegmented: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let theme: ReaderThemeV2
    let selectedStyle: TranslationStyle
    let onSelect: (TranslationStyle) -> Void

    private static let styles: [(style: TranslationStyle, title: String, sub: String)] = [
        (.literal,  String(localized: "Literal"),  String(localized: "Closer to source")),
        (.natural,  String(localized: "Natural"),  String(localized: "Reads like target")),
        (.literary, String(localized: "Literary"), String(localized: "Preserves register"))
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReTranslateSectionLabel(theme: theme, text: String(localized: "Style"))
            styleLayout {
                ForEach(Self.styles, id: \.style) { entry in
                    button(for: entry)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(ReadrPalette(theme: theme).paper)
            )
        }
    }

    private var styleLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 3))
            : AnyLayout(HStackLayout(spacing: 0))
    }

    private func button(for entry: (style: TranslationStyle, title: String, sub: String)) -> some View {
        let active = entry.style == selectedStyle
        return Button {
            onSelect(entry.style)
        } label: {
            VStack(spacing: 1) {
                Text(entry.title)
                    .readrSans(12.5, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Text(entry.sub)
                    .readrSans(10)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .frame(minHeight: ReadrDesign.minimumTarget)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(active
                        ? ReadrPalette(theme: theme).elevated
                        : Color.clear)
                    .shadow(color: Color.black.opacity(active ? 0.08 : 0), radius: 2, y: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reTranslateStyleButton-\(entry.style.rawValue)")
    }
}

// MARK: - Glossary toggle row

/// "Keep term overrides" row — the design's `keep-glossary` toggle.
/// vreader has no glossary feature yet; the toggle is wired UI state with
/// no current effect, so the user choice persists across re-translation
/// invocations when glossary support lands.
struct ReTranslateGlossaryToggleRow: View {
    let theme: ReaderThemeV2
    let keepGlossary: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 10) {
                Image(systemName: "note.text")
                    .readrSans(15)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Keep term overrides")
                        .readrSans(13.5, weight: .medium)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                    Text("Reuse glossary entries from the previous translation")
                        .readrSans(11)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                glossaryPill
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(ReadrPalette(theme: theme).paper)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reTranslateGlossaryToggle")
    }

    private var glossaryPill: some View {
        Capsule()
            .fill(keepGlossary
                ? Color(red: 0.23, green: 0.42, blue: 0.35)
                : ReadrPalette(theme: theme).line)
            .frame(width: 34, height: 20)
            .overlay(
                Circle()
                    .fill(Color.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                    .offset(x: keepGlossary ? 7 : -7),
                alignment: .center
            )
    }
}
