// Purpose: Feature #94 WI-1 — the pinned filter field at the top of the
// Contents tab, plus its live result-count line.
//
// Transcribed from the committed design
// (`dev-docs/designs/vreader-fidelity-v1/project/toc-filter-artboards.jsx`
// → `TOCFilterField`): an inline filled pill (38pt tall, 11pt radius) with
// a leading magnifier glyph, a "Filter chapters" placeholder, a `TextField`
// bound to the query, and a trailing clear (✕) button shown only when
// non-empty. Below it, while filtering, the live count line — wording from
// `TOCFilterCountLabel` ("N of M chapters" / "No chapters match"); hidden
// when the query is empty.
//
// The field is PINNED — `TOCSheet` places it OUTSIDE the contents
// `ScrollView` so it stays put while the chapter list scrolls (Gate-2 H2).
// Accessibility ids: `tocFilterField` (the text field) / `tocFilterCount`
// (the count line) per the design's accessibility spec.
//
// @coordinates-with: TOCSheet.swift, TOCSheet+Filter.swift,
//   TOCTitleFilter.swift (TOCFilterCountLabel), ReaderThemeV2.swift

import SwiftUI

/// The Contents-tab filter field + live count line. Themed via
/// `ReaderThemeV2`; the query binds back to `TOCSheet`'s `filterQuery`.
struct TOCFilterField: View {
    let theme: ReaderThemeV2
    @Binding var query: String
    /// Survivor count for the current query (drives the count line).
    let visibleCount: Int
    /// Total TOC entry count (the "of M" denominator).
    let totalCount: Int
    var isReadrPanel = false

    @FocusState private var isFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasQuery: Bool { !query.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                pill
                // Design's focused-state "Cancel" — clears the query + resigns focus.
                if isFocused {
                    Button("Cancel") {
                        query = ""
                        isFocused = false
                    }
                    .readrSans(14, weight: .medium, relativeTo: .callout)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("tocFilterCancel")
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
            .animation(.easeInOut(duration: 0.18), value: isFocused)
            if let countText = TOCFilterCountLabel.text(
                visibleCount: visibleCount,
                totalCount: totalCount,
                trimmedQuery: trimmedQuery
            ) {
                Text(countText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .padding(.top, 7)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("tocFilterCount")
                    .accessibilityValue(countText)
            }
        }
        .padding(.horizontal, isReadrPanel ? 12 : 18)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var pill: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isFocused ? ReadrPalette(theme: theme).ink : ReadrPalette(theme: theme).muted)

            TextField("", text: $query, prompt: placeholder)
                .readrSans(14, relativeTo: .callout)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .tint(ReadrPalette(theme: theme).ink)
                .focused($isFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .frame(minHeight: 44)
                .accessibilityIdentifier("tocFilterField")
                .accessibilityLabel("Filter chapters")

            if hasQuery {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tocFilterClear")
                .accessibilityLabel("Clear filter")
            }
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 44)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isReadrPanel ? ReadrPalette(theme: theme).paper : ReadrPalette(theme: theme).elevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isFocused ? ReadrPalette(theme: theme).ink : ReadrPalette(theme: theme).line, lineWidth: 1)
        )
    }

    private var placeholder: Text {
        Text("Filter chapters").foregroundColor(ReadrPalette(theme: theme).muted)
    }
}
