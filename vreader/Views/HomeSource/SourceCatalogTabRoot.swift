// Purpose: A catalog chosen from the sidebar, the Browse menu or the library's source menu, at
// the root of the Sources tab.
//
// Key decisions:
// - Host only: upstream reaches a catalog by pushing it from its library page, and has no
//   sidebar of catalogs. This page adds nothing of its own to the page it shows.
// - Its tab gives it a navigation stack of its own, so the folders and books pushed from it
//   never sit on the library's reader path, which holds the tab bar while it is not empty.
//
// @coordinates-with: ContentView.swift, OPDSFeedView.swift, HebrewBooksBrowserView.swift

import SwiftUI

struct SourceCatalogTabRoot: View {
    let selection: HomeSourceSelection
    let backToLibrary: () -> Void
    @ObservedObject private var store = OPDSCatalogStore.shared

    var body: some View {
        switch selection {
        case .hebrewBooks:
            HebrewBooksBrowserView(isTabRoot: true)
        case .catalog(let id):
            if let route = store.catalog(id: id).flatMap(OPDSFeedRoute.init(catalog:)) {
                // An edited address is another feed: the page starts over on it.
                OPDSFeedView(route: route, isTabRoot: true)
                    .id(route)
            } else {
                unavailable
            }
        case .library:
            unavailable
        }
    }

    private var unavailable: some View {
        ContentUnavailableView {
            Label("Catalog Unavailable", systemImage: "globe")
        } actions: {
            Button("Back to Library", action: backToLibrary)
        }
        .sourcesPageSurface()
    }
}
