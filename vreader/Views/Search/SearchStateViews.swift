// Readr's quiet in-panel search guidance, using VReader's existing copy/IDs.
// Small content centers in the native panel; larger accessibility text scrolls
// from the top instead of clipping behind the keyboard or a fixed spacer.
import SwiftUI

struct SearchNoResultsView: View {
    let query: String
    let theme: ReaderThemeV2

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("No matches for \u{201C}\(query)\u{201D}")
                    .readrSans(11, weight: .semibold, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Text("Try a different spelling or a partial word.")
                    .readrSans(11, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("searchNoResultsView")
    }
}

struct SearchPromptView: View {
    let theme: ReaderThemeV2

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Search this book")
                    .readrSans(11, weight: .semibold, relativeTo: .caption)
                Text(explanation)
                    .readrSans(11, relativeTo: .caption)
            }
            .foregroundStyle(ReadrPalette(theme: theme).muted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        // The surface still fills the panel down to the keyboard (bug319).
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("searchEmptyPromptView")
    }

    /// Keep the existing format-neutral explanation: the production query
    /// still tokenizes words, rather than accepting invented query operators.
    private var explanation: String {
        "Full-text search finds words anywhere in the book. "
        + "CJK text is tokenized, so Chinese, Japanese, and Korean "
        + "passages are searchable too."
    }
}
