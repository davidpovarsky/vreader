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

// MARK: - Provider list

/// The "Provider" section — one button per configured `ProviderProfile`.
/// Tapping a row updates the VM's selection.
struct ReTranslateProviderList: View {
    let theme: ReaderThemeV2
    let profiles: [ProviderProfile]
    let selectedProfileID: UUID
    let onSelect: (ProviderProfile) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReTranslateSectionLabel(theme: theme, text: String(localized: "Provider"))
            if profiles.isEmpty {
                emptyState
            } else {
                providerRows
            }
        }
    }

    private var emptyState: some View {
        Text("Configure an AI provider in Settings to enable re-translation.")
            .readrSans(12)
            .foregroundStyle(ReadrPalette(theme: theme).muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(ReadrPalette(theme: theme).paper)
            )
            .accessibilityIdentifier("reTranslateProvidersEmpty")
    }

    private var providerRows: some View {
        VStack(spacing: 0) {
            ForEach(Array(profiles.enumerated()), id: \.element.id) { index, profile in
                Button {
                    onSelect(profile)
                } label: {
                    providerRow(profile: profile, isFirst: index == 0)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("reTranslateProviderRow-\(profile.id.uuidString)")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: ReadrDesign.cardRadius)
                .fill(ReadrPalette(theme: theme).paper)
        )
    }

    private func providerRow(profile: ProviderProfile, isFirst: Bool) -> some View {
        let active = profile.id == selectedProfileID
        return HStack(spacing: 12) {
            ProviderGlyph(theme: theme, profile: profile, active: active)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name)
                    .readrSerif(17, weight: active ? .semibold : .regular, relativeTo: .headline)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Text(profile.kind.displayName)
                    .readrSans(11)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
            Spacer()
            if active {
                Image(systemName: "checkmark")
                    .readrSans(14, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).iris)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .overlay(alignment: .top) {
            if !isFirst {
                Rectangle()
                    .fill(ReadrPalette(theme: theme).line)
                    .frame(height: 0.5)
            }
        }
    }
}

// MARK: - Provider glyph

/// The square letter glyph next to a provider name. Pulls a fixed-palette
/// color keyed by the provider's `kind` so the glyph is consistent across
/// the picker without needing a registered icon per provider.
struct ProviderGlyph: View {
    let theme: ReaderThemeV2
    let profile: ProviderProfile
    let active: Bool

    var body: some View {
        let letter = String(profile.name.prefix(1)).uppercased()
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(ReadrPalette(theme: theme).paper)
                .overlay(RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(active ? ReadrPalette(theme: theme).iris : ReadrPalette(theme: theme).line,
                                  lineWidth: active ? 1 : 0.5))
                .frame(width: 28, height: 28)
            Text(letter.isEmpty ? "?" : letter)
                .readrSerif(14)
                .fontWeight(.bold)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
        }
    }

}

// MARK: - Model chips

/// Pill chips for the "Model" picker. Only rendered when there's more than
/// one model to choose from for the active provider.
struct ReTranslateModelChips: View {
    @Environment(\.layoutDirection) private var layoutDirection
    let theme: ReaderThemeV2
    let models: [String]
    let selectedModel: String
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReTranslateSectionLabel(theme: theme, text: String(localized: "Model"))
            ReTranslateFlowLayout(spacing: 6, layoutDirection: layoutDirection) {
                ForEach(models, id: \.self) { model in
                    chip(model)
                }
            }
        }
    }

    private func chip(_ model: String) -> some View {
        let active = model == selectedModel
        return Button {
            onSelect(model)
        } label: {
            Text(model)
                .readrSans(12, weight: .medium)
                .foregroundStyle(active
                    ? ReadrPalette(theme: theme).paper
                    : ReadrPalette(theme: theme).ink)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(active
                            ? ReadrPalette(theme: theme).ink
                            : ReadrPalette(theme: theme).paper)
                )
                .frame(minHeight: ReadrDesign.minimumTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reTranslateModelChip-\(model)")
    }
}

// `ReTranslateFlowLayout` (used above by `ReTranslateModelChips`) lives in
// `ReTranslateFlowLayout.swift` so this file stays under the ~300-LoC
// budget (rule 50 §9).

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
