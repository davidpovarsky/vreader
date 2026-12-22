// From Nook (commit 29def665f25b265ea896926a4702b9120540e5c8), NookiOS/RootView.swift (ReaderPushingList, CompactSearchButton); an excerpt.
// MIT License, Copyright (c) 2026 Tim. The full notice is in Vendor/NookKit/LICENSE.
import SwiftUI
import NookKit
private struct CompactSearchButton: ViewModifier {
    @Binding var searchText: String
    @Binding var isSearching: Bool
    let enabled: Bool
    @State private var presented = false

    func body(content: Content) -> some View {
        if !enabled {
            content
        } else if isSearching {
            content
                .searchable(text: $searchText, isPresented: $presented, prompt: Text("Search Articles", bundle: .module))
                .task { presented = true }
                .onChange(of: presented) { _, nowPresented in
                    if !nowPresented {
                        searchText = ""
                        isSearching = false
                    }
                }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isSearching = true } label: {
                        Label(String(localized: "Search Articles", bundle: .module), systemImage: "magnifyingglass")
                    }
                }
            }
        }
    }
}

struct ReaderPushingList<Top: View>: View {
    @Bindable var store: ReaderStore
    /// When true, this view owns the compact search UI (a toolbar button that
    /// reveals the search field on demand). Home passes false and provides its own
    /// segment-morphing search bar instead.
    var providesSearch: Bool = true
    /// Forwarded to the article list's empty state (Home passes the switch-to-All
    /// action; other sources pass nil).
    var onShowAllArticles: (() -> Void)? = nil
    let top: () -> Top
    /// The article captured when a row is tapped — the value the reader renders.
    /// The workspace also uses this destination when a saved URL sheet closes.
    @Binding private var pushed: Article?
    @State private var isSearching = false
    @Environment(TabBarChrome.self) private var tabChrome

    init(
        store: ReaderStore,
        pushed: Binding<Article?>,
        providesSearch: Bool = true,
        onShowAllArticles: (() -> Void)? = nil,
        @ViewBuilder top: @escaping () -> Top = { EmptyView() }
    ) {
        self.store = store
        _pushed = pushed
        self.providesSearch = providesSearch
        self.onShowAllArticles = onShowAllArticles
        self.top = top
    }

    var body: some View {
        VStack(spacing: 0) {
            top()
            ArticleList(store: store, selection: selectionBinding, managesSearch: false, onShowAllArticles: onShowAllArticles)
        }
        // Keep the list tail above the floating tab bar (inside the stack, so
        // the inset actually reaches the scroll view).
        .modifier(TabBarInset())
        .modifier(CompactSearchButton(searchText: $store.searchText, isSearching: $isSearching, enabled: providesSearch))
        // The custom glass tab bar pops away while a reader is pushed and
        // returns on pop (the store's selection survives pops, so the pushed
        // state here is the reliable signal). Host: `initial`, because a reader open on
        // iPad is already pushed when a narrowed window mounts this list.
        .onChange(of: pushed == nil, initial: true) { _, popped in
            tabChrome.setReaderOpen(!popped)
        }
        .navigationDestination(item: $pushed) { _ in
            // Drive the reader from the binding (not the closure's snapshot) so
            // previous/next swipe can move it in place.
            ReaderDetailView(store: store, articleOverride: $pushed)
                // Hide the tab bar while reading (native push-driven hide; it
                // returns on pop).
                .toolbar(.hidden, for: .tabBar)
        }
    }

    /// Selecting a row captures the article's value (while it's still in the
    /// current scope) and mirrors its id into the store so the mark-read dwell
    /// runs. Clearing (back navigation) pops the reader.
    private var selectionBinding: Binding<Article.ID?> {
        Binding(
            get: { pushed?.id },
            set: { id in
                if let id, let article = store.visibleArticles.first(where: { $0.id == id }) {
                    pushed = article
                    store.selectedArticleID = id
                } else {
                    pushed = nil
                }
            }
        )
    }
}

