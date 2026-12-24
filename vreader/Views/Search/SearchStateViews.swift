// The search panel's empty states, in the system's own form.
import SwiftUI

struct SearchNoResultsView: View {
    let query: String
    let theme: ReaderThemeV2

    var body: some View {
        ContentUnavailableView.search(text: query)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("searchNoResultsView")
    }
}

struct SearchPromptView: View {
    let theme: ReaderThemeV2
    var scopeNote: String? = nil

    var body: some View {
        ContentUnavailableView {
            Label("Search this book", systemImage: "magnifyingglass")
        } description: {
            Text(scopeNote ?? String(localized: "Type a word to see every place it appears."))
        }
        // Fills the panel down to the keyboard (bug #319).
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("searchEmptyPromptView")
    }
}
