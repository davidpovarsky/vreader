// Purpose: Search inside the open book, in Apple's own search field and list.
//
// Key decisions:
// - The view model, the query rules and the result navigation are unchanged; only the panel is native.
// - Results are named by the chapter they are in. A plain text file is indexed in blocks whose
//   number ("Section 2") says nothing to a reader, so without a chapter there is no name at all.
//
// @coordinates-with SearchViewModel.swift, SearchResultsGroupedList.swift,
//   SearchResultRow.swift, SearchViewActions.swift, SearchStateViews.swift

import SwiftUI

/// Full-text search view for a book.
struct SearchView: View {
    @Bindable var viewModel: SearchViewModel
    /// Visual-identity-v2 theme tokens for the re-skinned chrome
    /// (feature #63). Defaults to `.paper` so callers / previews that
    /// omit it keep working — a strictly additive presentation input,
    /// not a behavioral change.
    var theme: ReaderThemeV2 = .paper
    let onNavigate: (Locator) -> Void
    let onDismiss: () -> Void

    /// The book title for the search-bar placeholder ("Search {title}").
    /// Defaults to a neutral phrase when the host omits it.
    var bookTitle: String = String(localized: "this book")
    var onNavigateResult: ((SearchResult) -> Void)? = nil
    var onRetrySource: (() -> Void)? = nil
    /// What the search covers, when that is not the whole book: an online book's downloaded chapters.
    var scopeNote: String? = nil

    /// Bundles the host callbacks for testable wiring (WI-1).
    private var actions: SearchViewActions {
        Self.makeActions(onCancel: onDismiss, onNavigate: onNavigate,
            onNavigateResult: onNavigateResult)
    }

    /// The chapter a result is in, when the host knows the book's contents.
    var sectionTitle: ((Locator) -> String?)? = nil

    @State private var searchIsPresented = false

    var body: some View {
        NavigationStack {
            searchContent
                .readerNativePanel(theme)
                .navigationTitle("Search")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        ReaderPanelCloseButton(identifier: "searchCancelButton") {
                            viewModel.cancelPendingSearch()
                            actions.cancel()
                        }
                    }
                    if viewModel.supportsPDFSearchModes {
                        ToolbarItem(placement: .primaryAction) { modeMenu }
                    }
                }
                .searchable(text: $viewModel.query, isPresented: $searchIsPresented,
                            placement: .navigationBarDrawer(displayMode: .always),
                            prompt: Text("Search \(bookTitle)"))
                // The close button stays while typing: an iPad popover has no other way out on screen.
                // On an iPhone the field's own cancel button takes its place.
                .searchPresentationToolbarBehavior(
                    UIDevice.current.userInterfaceIdiom == .phone ? .automatic : .avoidHidingContent)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(of: .search) {
                    Task {
                        if let result = await viewModel.submitFirstResult() { actions.navigate(to: result) }
                    }
                }
        }
        .alert("Search Error", isPresented: .init(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.clearError() } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        // Bug #223: without a container of its own, the identifier lands on every leaf.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("searchView")
        .onAppear {
            searchIsPresented = viewModel.sourceUnavailableReason == nil
            if viewModel.results.isEmpty { viewModel.retriggerIfNeeded() }
        }
        .onChange(of: viewModel.sourceUnavailableReason) { _, reason in
            searchIsPresented = reason == nil
        }
        .onChange(of: searchIsPresented) { wasPresented, isPresented in
            // On an iPhone the field's cancel button is the panel's only one while typing, so it closes both.
            guard wasPresented, !isPresented, UIDevice.current.userInterfaceIdiom == .phone,
                  viewModel.sourceUnavailableReason == nil else { return }
            viewModel.cancelPendingSearch()
            actions.cancel()
        }
        .onDisappear { viewModel.cancelPendingSearch() }
    }

    private var modeMenu: some View {
        Menu {
            Picker("PDF search mode", selection: $viewModel.pdfSearchMode) {
                ForEach(ReadrPDFSearchMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
        } label: {
            Label("PDF search mode", systemImage: "line.3.horizontal.decrease")
        }
        .accessibilityValue(viewModel.pdfSearchMode.title)
        .accessibilityIdentifier("pdfSearchModeMenu")
    }

    // MARK: - Testable wiring

    /// Builds the sheet's callback contract — extracted so `SearchView`'s
    /// wiring is verifiable without rendering the SwiftUI view.
    static func makeActions(
        onCancel: @escaping () -> Void,
        onNavigate: @escaping (Locator) -> Void,
        onNavigateResult: ((SearchResult) -> Void)? = nil
    ) -> SearchViewActions {
        SearchViewActions(onCancel: onCancel, onNavigate: onNavigate, onNavigateResult: onNavigateResult)
    }

    // MARK: - Content

    @ViewBuilder
    private var searchContent: some View {
        if let reason = viewModel.sourceUnavailableReason {
            unavailableSource(reason)
        } else {
            availableContent
        }
    }

    @ViewBuilder
    private var availableContent: some View {
        switch Self.contentState(
            isSearching: viewModel.isSearching,
            resultsEmpty: viewModel.results.isEmpty,
            noResultsFound: viewModel.noResultsFound,
            query: viewModel.query
        ) {
        case .loading:
            loadingView
        case .noResults:
            SearchNoResultsView(query: viewModel.query, theme: theme)
        case .prompt:
            SearchPromptView(theme: theme, scopeNote: scopeNote)
        case .results:
            resultsList
        }
    }

    private func unavailableSource(_ reason: String) -> some View {
        ContentUnavailableView {
            Label(reason, systemImage: "doc.text.magnifyingglass")
        } actions: {
            if let onRetrySource {
                Button("Retry", action: onRetrySource)
                    .accessibilityIdentifier("pdfSearchRetryButton")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdfSearchUnavailable")
    }

    /// The four mutually-exclusive content states the sheet body shows.
    enum SearchContentState: Equatable {
        /// First search in flight, nothing to show yet.
        case loading
        /// A non-empty query produced no matches.
        case noResults
        /// The empty-query prompt (the search-this-book explainer).
        case prompt
        /// The grouped results list.
        case results
    }

    /// Resolves which content state to render from the view-model's
    /// observable surface. Pure + static so it is unit-testable without
    /// rendering. The prompt branch keys on the *trimmed* query — a
    /// whitespace-only query (`"   "`) is empty input, not a
    /// zero-result search, and must show the prompt rather than a
    /// "0 matches" grouped list (Gate-4 round-1 finding).
    static func contentState(
        isSearching: Bool,
        resultsEmpty: Bool,
        noResultsFound: Bool,
        query: String
    ) -> SearchContentState {
        if isSearching && resultsEmpty {
            return .loading
        }
        if noResultsFound {
            return .noResults
        }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if resultsEmpty && trimmed.isEmpty {
            return .prompt
        }
        return .results
    }

    /// Results by chapter, with the pagination affordance as the last row.
    private var resultsList: some View {
        SearchResultsGroupedList(
            results: viewModel.results,
            query: viewModel.query,
            theme: theme,
            onSelect: { actions.navigate(to: $0) },
            compactPDF: viewModel.supportsPDFSearchModes,
            compactCountSummary: viewModel.resultCountSummary,
            plainPDFSnippet: viewModel.supportsPDFSearchModes && viewModel.pdfSearchMode != .indexed,
            sectionTitle: sectionTitle,
            scopeNote: scopeNote,
            footer: { paginationFooter }
        )
    }

    @ViewBuilder
    private var paginationFooter: some View {
        if viewModel.isSearching && !viewModel.results.isEmpty {
            ProgressView().frame(maxWidth: .infinity)
        } else if viewModel.hasMore {
            Button("Load more results") { Task { await viewModel.loadMore() } }
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("loadMoreButton")
        }
    }

    private var loadingView: some View {
        ProgressView("Searching...")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("searchLoadingView")
    }
}
