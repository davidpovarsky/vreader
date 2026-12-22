// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Library/LibraryTabRoot.swift.
// Upstream's sections over the host's sources: its public libraries hold HebrewBooks, its remote
// libraries the saved OPDS catalogs, its source configurations the Legado sources by group, its
// subscriptions the articles. The enclosing library stack owns navigation.
// Host additions: the last section, which goes to the library's own books and PDFs; a card that
// adds the first catalog, which upstream keeps in a settings page the host does not have; and a
// search that looks at every section. Left out: rule modules, and the first-launch card, which
// tells the reader to add sources in Settings.

import NookKit
import SwiftData
import SwiftUI

struct LibraryTabRoot: View {
    @Binding var position: ScrollPosition
    @Binding var query: String
    /// The library's own shelves. Its catalogs and HebrewBooks are this page's to list.
    let entries: [UnifiedSourceEntry]
    let open: (UnifiedSourceRoute) -> Void
    let subscriptions: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(ExploreSettings.showsGridKey) private var showsGrid = true
    @ObservedObject private var catalogs = OPDSCatalogStore.shared
    @Query(filter: #Predicate<BookSource> { $0.enabled },
           sort: [SortDescriptor(\BookSource.customOrder), SortDescriptor(\BookSource.sourceName)])
    private var bookSources: [BookSource]
    @State private var hebrewBooksCount: Int?

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func matches(_ texts: String?...) -> Bool {
        trimmedQuery.isEmpty || texts.contains { $0?.localizedStandardContains(trimmedQuery) == true }
    }

    private var shelves: [UnifiedSourceEntry] {
        entries.filter { ($0.route == .allBooks || $0.route == .pdfs) && matches($0.title) }
    }

    private var matchingCatalogs: [OPDSSavedCatalog] {
        catalogs.catalogs.filter { matches($0.name, Self.host(of: $0)) }
    }

    private var matchingSources: [BookSource] {
        bookSources.filter { matches($0.sourceName, $0.sourceURL, $0.sourceGroup) }
    }

    private var articlesTitle: String { String(localized: "Articles & RSS") }

    var body: some View {
        let showsHebrewBooks = matches("HebrewBooks", "היברובוקס")
        let showsArticles = matches(articlesTitle)
        let shownCatalogs = matchingCatalogs
        let shownSources = matchingSources
        let shownShelves = shelves
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.xl) {
                if showsHebrewBooks { publicLibrariesSection }
                remoteLibrariesSection(shownCatalogs)
                sourcesSection(shownSources)
                if showsArticles { subscriptionsSection }
                if !shownShelves.isEmpty {
                    LibrarySection(String(localized: "Library"), isLazy: false) { layout in
                        ConnectedSourceTiles(entries: shownShelves, layout: layout, onOpen: open)
                    }
                }
            }
            // The page's full width even when a search finds nothing.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
            .animation(reduceMotion ? nil : DSAnimation.standard, value: showsGrid)
            .rootTabTitleScrollAnchor()
        }
        .scrollPosition($position)
        .overlay {
            if !trimmedQuery.isEmpty, !showsHebrewBooks, !showsArticles, shownCatalogs.isEmpty, shownSources.isEmpty,
               shownShelves.isEmpty {
                ContentUnavailableView.search(text: trimmedQuery)
            }
        }
        .rootTabSearchScrollEdges()
        .scrollDismissesKeyboard(.immediately)
        // Upstream PageBackgroundView(scope: .library): its base is DSColor.groupedBackground.
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .rootTabTitle(String(localized: "Sources"), onScroll: .minimizesBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { moreControl }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search sources")
        .keepsBarWhileSearching()
        .onAppear { catalogs.reload() }
        .task { await countHebrewBooks() }
    }

    // MARK: •••

    private var moreControl: some View {
        Menu {
            NavigationLink { BookSourceListView() } label: {
                Label(sourcesText("Manage book sources"), systemImage: "slider.horizontal.3")
            }
            NavigationLink { OPDSCatalogListView() } label: {
                Label(sourcesText("Manage Catalogs"), systemImage: "globe")
            }
            Divider()
            LibraryLayoutMenuItems()
        } label: {
            Image(systemName: "ellipsis")
                .accessibilityHidden(true)
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("library.more")
    }

    // MARK: Sections

    private var publicLibrariesSection: some View {
        LibrarySection(sourcesText("Public libraries"), isLazy: false) { layout in
            NavigationLink { HebrewBooksBrowserView() } label: {
                ExploreEntryLabel(title: "HebrewBooks", artwork: .symbol("book.closed"), layout: layout,
                                  subtitle: sourcesText("Scanned Hebrew books"),
                                  detail: hebrewBooksCount.map { sourcesText("\($0) books") })
            }
            .buttonStyle(ExploreTileButtonStyle())
            .accessibilityLabel(Text(verbatim: "HebrewBooks"))
            .accessibilityIdentifier("yueduSource_" + UnifiedSourceRoute.hebrewBooks.id)
        }
    }

    /// The catalogs saved, each a card of its own; before the first one, the card that adds it.
    @ViewBuilder
    private func remoteLibrariesSection(_ shown: [OPDSSavedCatalog]) -> some View {
        if !shown.isEmpty {
            LibrarySection(String(localized: "OPDS Catalogs"), isLazy: false) {
                NavigationLink { OPDSCatalogListView() } label: { LibrarySectionAccessoryLabel() }
                    .accessibilityLabel(sourcesText("Manage Catalogs"))
                    .accessibilityIdentifier("yueduSourceCatalogs")
            } content: { layout in
                ForEach(shown) { catalogTile($0, layout: layout) }
            }
        } else if catalogs.catalogs.isEmpty, matches(String(localized: "OPDS Catalogs")) {
            LibrarySection(String(localized: "OPDS Catalogs"), isLazy: false) { layout in
                NavigationLink { OPDSCatalogListView() } label: {
                    ExploreEntryLabel(title: String(localized: "Add Catalog"), artwork: .neutral("plus"), layout: layout)
                }
                .buttonStyle(ExploreTileButtonStyle())
                .accessibilityIdentifier("yueduSourceCatalogs")
            }
        }
    }

    private func catalogTile(_ catalog: OPDSSavedCatalog, layout: ExploreEntryLabel.Layout) -> some View {
        NavigationLink {
            if let route = OPDSFeedRoute(catalog: catalog) {
                OPDSFeedView(route: route)
            } else {
                // An address saved before the editor checked it: correct it there.
                OPDSCatalogEditor(catalog: catalog)
            }
        } label: {
            ExploreEntryLabel(title: catalog.name, artwork: .symbol("globe"), layout: layout,
                              subtitle: sourcesText("OPDS library"), detail: Self.host(of: catalog))
        }
        .buttonStyle(ExploreTileButtonStyle())
        .accessibilityLabel(catalog.name)
        .accessibilityIdentifier("yueduSource_" + UnifiedSourceRoute.catalog(catalog.id).id)
    }

    /// Never the whole address: it can carry a name and a password.
    private static func host(of catalog: OPDSSavedCatalog) -> String? {
        URLComponents(string: catalog.url)?.host
    }

    /// Every enabled source behind one card, then a card for each group; a search shows the
    /// sources themselves. Nothing while there are none: ••• leads to adding one.
    @ViewBuilder
    private func sourcesSection(_ shown: [BookSource]) -> some View {
        if !shown.isEmpty {
            // Eager, as upstream is on iOS 27: a lazy grid kept its later rows from VoiceOver.
            LibrarySection(String(localized: "Book Sources"), isLazy: !trimmedQuery.isEmpty) {
                NavigationLink { BookSourceListView() } label: { LibrarySectionAccessoryLabel() }
                    .accessibilityLabel(sourcesText("Manage book sources"))
                    .accessibilityIdentifier("library.sources")
            } content: { layout in
                if trimmedQuery.isEmpty {
                    sourceGroupTile(nil, count: shown.count, layout: layout)
                    ForEach(BookSourceGroups.counts(of: shown)) { group in
                        sourceGroupTile(group.name, count: group.count, layout: layout)
                    }
                } else {
                    ForEach(shown) { LibrarySourceEntry(source: $0, layout: layout) }
                }
            }
        }
    }

    private func sourceGroupTile(_ group: String?, count: Int, layout: ExploreEntryLabel.Layout) -> some View {
        let title = group ?? sourcesText("All sources")
        return NavigationLink { LibrarySourcesView(group: group) } label: {
            ExploreEntryLabel(title: title, artwork: group == nil ? .source : .neutral("folder.fill"), layout: layout,
                              corner: .count(count))
        }
        .buttonStyle(ExploreTileButtonStyle())
        .accessibilityLabel(title)
        .accessibilityValue(count.formatted())
        .accessibilityIdentifier(group.map { "library.group." + $0 } ?? "library.sources.all")
    }

    private var subscriptionsSection: some View {
        LibrarySection(sourcesText("Subscriptions"), isLazy: false) { layout in
            let unread = ReaderStore.shared.unreadCount()
            let feeds = ReaderStore.shared.feeds.count
            Button(action: subscriptions) {
                ExploreEntryLabel(title: articlesTitle, artwork: .symbol("newspaper.fill"), layout: layout,
                                  subtitle: feeds == 0 ? nil : sourcesText("\(feeds) feeds"),
                                  corner: unread > 0 ? .count(unread) : nil)
            }
            .buttonStyle(ExploreTileButtonStyle())
            .accessibilityLabel(articlesTitle)
            .accessibilityValue(unread > 0 ? unread.formatted() : "")
            .accessibilityIdentifier("yueduSourceArticles")
        }
    }

    /// How many books the installed catalog lists. Never installs it: that is for opening it.
    private func countHebrewBooks() async {
        let service = HebrewBooksCatalogService.shared
        guard hebrewBooksCount == nil, (try? await service.databaseExists()) == true else { return }
        hebrewBooksCount = try? await service.countBooks()
    }
}
