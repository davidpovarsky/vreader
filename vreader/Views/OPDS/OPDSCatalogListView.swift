// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Settings/
// RemoteLibrarySettingsView.swift. The host has one kind of remote library, OPDS, and no
// example catalogs. Host addition: a row's long press or leading swipe browses the catalog,
// which upstream does only from the library page.
//
// @coordinates-with: OPDSCatalogStore.swift, OPDSCatalogEditor.swift, OPDSFeedView.swift,
//   LibraryViewSheets.swift

import SwiftUI

/// Every OPDS connection in one place, as configuration. A connection is a library the reader
/// adds, edits or removes here; browsing it is the Sources page's job.
struct OPDSCatalogListView: View {
    @ObservedObject private var store = OPDSCatalogStore.shared
    @State private var browsed: OPDSFeedRoute?

    var body: some View {
        List {
            Section {
                ForEach(store.catalogs) { catalog in
                    row(catalog)
                }
                NavigationLink {
                    OPDSCatalogEditor()
                } label: {
                    SourcesActionLabel(title: String(localized: "Add Catalog"), systemImage: "plus")
                }
                .accessibilityIdentifier("opdsAddCatalog")
            } header: {
                Text(sourcesText("OPDS libraries")).foregroundStyle(DSColor.textSecondary)
            }
            .sourcesSectionSurface()
        }
        .sourcesPageSurface()
        .navigationTitle("OPDS Catalogs")
        .toolbarTitleDisplayMode(.inline)
        .accessibilityIdentifier("opdsCatalogList")
        .navigationDestination(item: $browsed) { OPDSFeedView(route: $0) }
        .onAppear { store.reload() }
    }

    private func row(_ catalog: OPDSSavedCatalog) -> some View {
        let route = OPDSFeedRoute(catalog: catalog)
        return NavigationLink {
            OPDSCatalogEditor(catalog: catalog)
        } label: {
            OPDSCatalogRow(catalog: catalog)
        }
        .accessibilityIdentifier("opdsCatalog_\(catalog.id)")
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { store.delete(id: catalog.id) } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading) {
            if let route {
                Button { browsed = route } label: {
                    Label(sourcesText("Browse"), systemImage: "books.vertical")
                }
                .tint(DSColor.accent)
            }
        }
        .contextMenu {
            if let route {
                Button { browsed = route } label: {
                    Label(sourcesText("Browse"), systemImage: "books.vertical")
                }
            }
            Button(role: .destructive) { store.delete(id: catalog.id) } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

/// A connection's name and server, read by VoiceOver as one element.
private struct OPDSCatalogRow: View {
    let catalog: OPDSSavedCatalog

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(catalog.name).foregroundStyle(DSColor.textPrimary)
            // The full address: an unnamed connection is named after its host, so the host
            // alone would repeat the name.
            Text(catalog.url)
                .font(DSFont.caption)
                .foregroundStyle(DSColor.textSecondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
