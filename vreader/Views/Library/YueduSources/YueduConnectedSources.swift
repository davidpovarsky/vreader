import NookKit
import SwiftUI

// VReader host adapter. Original Yuedu card/section/grid implementations draw
// the view; no recreated card body and no independent library storage.
struct YueduConnectedSources: View {
    let entries: [UnifiedSourceEntry]
    let onOpen: (UnifiedSourceRoute) -> Void
    let onManage: () -> Void

    var body: some View {
        LibrarySection(String(localized: "Sources", table: "YueduSources"), accessory: {
            Menu {
                LibraryLayoutMenuItems()
                Divider()
                Button(String(localized: "Manage Catalogs", table: "YueduSources"), systemImage: "slider.horizontal.3", action: onManage)
            } label: {
                LibrarySectionAccessoryLabel()
            }
            .accessibilityLabel(String(localized: "Source layout and settings", table: "YueduSources"))
        }) { layout in
            ConnectedSourceTiles(entries: entries, layout: layout, onOpen: onOpen)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yueduConnectedSources")
    }
}

// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Library/LibraryTabRoot.swift
// (blob d5b56aaeb719d95d5205dd7f961f7d220edd7a6b). The enclosing library stack owns
// navigation. The host provides library entries and OPDS, RSS and source management routes.
struct LibraryTabRoot: View {
    @Binding var position: ScrollPosition
    @Binding var query: String
    let entries: [UnifiedSourceEntry]
    let open: (UnifiedSourceRoute) -> Void
    let subscriptions: () -> Void
    let catalogs: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(ExploreSettings.showsGridKey) private var showsGrid = true

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingSources: [UnifiedSourceEntry] {
        entries.filter {
            trimmedQuery.isEmpty || $0.title.localizedStandardContains(trimmedQuery)
                || $0.subtitle?.localizedStandardContains(trimmedQuery) == true
        }
    }

    private var rssTitle: String { String(localized: "Articles & RSS") }
    private var opdsTitle: String { String(localized: "OPDS Catalogs") }
    private func matches(_ title: String) -> Bool {
        trimmedQuery.isEmpty || title.localizedStandardContains(trimmedQuery)
    }

    var body: some View {
        let matchesRSS = matches(rssTitle)
        let matchesOPDS = matches(opdsTitle)
        let results = matchingSources
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.xl) {
                if matchesRSS || matchesOPDS {
                    LibrarySection(String(localized: "Sources"), isLazy: false) { layout in
                        if matchesRSS {
                            let unread = ReaderStore.shared.unreadCount()
                            Button(action: subscriptions) {
                                ExploreEntryLabel(title: rssTitle, artwork: .symbol("newspaper.fill"),
                                                  layout: layout, corner: unread > 0 ? .count(unread) : nil)
                            }
                            .buttonStyle(ExploreTileButtonStyle())
                            .accessibilityLabel(rssTitle)
                            .accessibilityValue(unread > 0 ? unread.formatted() : "")
                            .accessibilityIdentifier("yueduSourceArticles")
                        }
                        if matchesOPDS {
                            Button(action: catalogs) {
                                ExploreEntryLabel(title: opdsTitle, artwork: .symbol("globe"), layout: layout)
                            }
                            .buttonStyle(ExploreTileButtonStyle())
                            .accessibilityIdentifier("yueduSourceCatalogs")
                        }
                    }
                }
                if !results.isEmpty {
                    LibrarySection(String(localized: "Library")) { layout in
                        ConnectedSourceTiles(entries: results, layout: layout, onOpen: open)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
            .animation(reduceMotion ? nil : DSAnimation.standard, value: showsGrid)
        }
        .scrollPosition($position)
        .overlay {
            if !trimmedQuery.isEmpty && results.isEmpty && !matchesRSS && !matchesOPDS {
                ContentUnavailableView.search(text: trimmedQuery)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        // Upstream PageBackgroundView(scope: .library): its base is DSColor.groupedBackground.
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .navigationTitle("Sources")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { moreControl }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search sources")
    }

    private var moreControl: some View {
        Menu {
            NavigationLink {
                BookSourceListView()
            } label: {
                Label("Book Sources", systemImage: "slider.horizontal.3")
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
}


private struct ConnectedSourceTiles: View {
    let entries: [UnifiedSourceEntry]
    let layout: ExploreEntryLabel.Layout
    let onOpen: (UnifiedSourceRoute) -> Void

    var body: some View {
        ForEach(entries) { entry in
            Button {
                onOpen(entry.route)
            } label: {
                ExploreEntryLabel(title: entry.title, artwork: .symbol(entry.symbol),
                                  layout: layout, subtitle: entry.subtitle,
                                  corner: entry.count.map { .count($0) })
            }
            .buttonStyle(ExploreTileButtonStyle())
            .accessibilityIdentifier("yueduSource_" + entry.id)
            .accessibilityLabel(entry.title)
            .accessibilityValue(entry.count.map { String($0) } ?? "")
        }
    }
}
