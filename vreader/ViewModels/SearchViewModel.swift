// Purpose: ViewModel for full-text search with debounced query and pagination.
//
// Key decisions:
// - @Observable + @MainActor for SwiftUI integration.
// - 300ms debounce on query changes to avoid excessive FTS5 queries.
// - Cancels previous search on new query input.
// - Empty query immediately clears results.
// - Pagination via loadMore() for infinite scroll.
// - Uses protocol SearchProviding for testability.
//
// @coordinates-with SearchService.swift, SearchView.swift

import Foundation

/// ViewModel for the search interface.
@Observable
@MainActor
final class SearchViewModel {

    // MARK: - Published State

    /// Current search query text.
    var query: String = "" {
        didSet {
            if oldValue != query {
                onQueryChanged()
            }
        }
    }

    /// Current page of search results.
    private(set) var results: [SearchResult] = []

    /// The service's total, if it knows the complete result count.
    private(set) var totalEstimate: Int?

    var resultCountSummary: String {
        let count = totalEstimate ?? results.count
        let summary = totalEstimate == nil && hasMore
            ? String(localized: "\(count) results loaded") : String(localized: "\(count) results")
        let qualifier = supportsPDFSearchModes && pdfSearchMode == .hebrewSpacing
            ? " · " + String(localized: "may include possible matches") : ""
        return summary + qualifier
    }

    /// Whether a search is in progress.
    private(set) var isSearching = false

    /// Whether more results are available.
    private(set) var hasMore = false

    /// Error message from the last failed search, if any.
    var errorMessage: String?

    /// A live source must authorize access before persisted search rows can be read.
    private var indexedUnavailableReason: String?
    private var liveUnavailableReason: String?
    private var liveDocumentIdentity: UUID?
    private var liveDocumentGeneration: UInt64?
    var sourceUnavailableReason: String? {
        supportsPDFSearchModes && pdfSearchMode != .indexed ? liveUnavailableReason : indexedUnavailableReason
    }

    typealias LivePDFSearch = @MainActor (String, ReadrPDFSearchMode, Int, Int) async throws -> SearchResultPage
    private let livePDFSearch: LivePDFSearch?
    var supportsPDFSearchModes: Bool { livePDFSearch != nil }
    var pdfSearchMode: ReadrPDFSearchMode = .indexed {
        didSet { if oldValue != pdfSearchMode { onQueryChanged() } }
    }

    /// Whether no results were found for a non-empty query.
    var noResultsFound: Bool {
        sourceUnavailableReason == nil && !query.isEmpty && results.isEmpty
            && !isSearching && errorMessage == nil && hasSearched
    }

    // MARK: - Private

    private let searchService: any SearchProviding
    private let bookFingerprint: DocumentFingerprint
    private let pageSize: Int
    private let debounceInterval: Duration

    private var currentPage = 0
    private var searchTask: Task<Void, Never>?
    private var hasSearched = false
    private var requestGeneration: UInt64 = 0

    // MARK: - Init

    init(
        searchService: any SearchProviding,
        bookFingerprint: DocumentFingerprint,
        pageSize: Int = 20,
        debounceInterval: Duration = .milliseconds(300),
        sourceUnavailableReason: String? = nil,
        livePDFSearch: LivePDFSearch? = nil
    ) {
        self.searchService = searchService
        self.bookFingerprint = bookFingerprint
        self.pageSize = pageSize
        self.debounceInterval = debounceInterval
        self.indexedUnavailableReason = sourceUnavailableReason
        self.liveUnavailableReason = sourceUnavailableReason
        self.livePDFSearch = livePDFSearch
        // A literal find misses pointed Hebrew (הַיּוֹצֵא for היוצא). This one finds it too.
        self.pdfSearchMode = livePDFSearch == nil ? .indexed : .normalized
    }

    // MARK: - Actions

    /// Loads the next page of results.
    func loadMore() async {
        guard sourceUnavailableReason == nil, hasMore, !isSearching else { return }
        // Advance only after this request succeeds. A stale failed append
        // cannot roll back a newer query's page or make retry skip results.
        _ = await performSearch(query: trimmedQuery, page: currentPage + 1,
            appendResults: true, generation: requestGeneration)
    }

    /// Return submits the current field immediately, independent of debounce
    /// or cached rows. Only the still-current request can return a destination.
    func submitFirstResult() async -> SearchResult? {
        let request = beginRequest()
        let query = trimmedQuery
        guard sourceUnavailableReason == nil, !query.isEmpty else { return nil }
        let published = await performSearch(query: query, page: 0,
            appendResults: false, generation: request)
        return published ? results.first : nil
    }

    /// Teardown invalidates even services that do not observe Task cancellation.
    func cancelPendingSearch() {
        requestGeneration &+= 1
        searchTask?.cancel()
        searchTask = nil
        isSearching = false
    }

    /// Invalidation clears both visible rows and non-cancellable service responses.
    /// The query is retained so a successful unlock/retry can run it again.
    func setSourceUnavailableReason(_ reason: String?) {
        guard indexedUnavailableReason != reason else { return }
        indexedUnavailableReason = reason
        if !supportsPDFSearchModes || pdfSearchMode == .indexed { _ = beginRequest() }
    }

    /// A changed live document invalidates every mode's rows. Native Find
    /// does not wait for SQLite indexing, nor read stale persisted text.
    func setLivePDFSource(identity: UUID?, generation: UInt64?, unavailableReason: String?) {
        guard supportsPDFSearchModes else { return }
        guard identity != liveDocumentIdentity || generation != liveDocumentGeneration
            || unavailableReason != liveUnavailableReason else { return }
        liveDocumentIdentity = identity
        liveDocumentGeneration = generation
        liveUnavailableReason = unavailableReason
        indexedUnavailableReason = unavailableReason ?? String(localized: "Preparing PDF search…")
        _ = beginRequest()
        if pdfSearchMode != .indexed && unavailableReason == nil { retriggerIfNeeded() }
    }

    /// Clears the current error message.
    func clearError() {
        errorMessage = nil
    }

    /// Re-triggers the current search if the user already has a query.
    /// Called after the search index finishes building so results appear
    /// without the user needing to retype.
    func retriggerIfNeeded() {
        let query = trimmedQuery
        guard sourceUnavailableReason == nil, !query.isEmpty else { return }
        let request = beginRequest()
        searchTask = Task { [weak self] in
            _ = await self?.performSearch(query: query, page: 0,
                appendResults: false, generation: request)
        }
    }

    // MARK: - Private

    private func onQueryChanged() {
        let request = beginRequest()

        // Clear any temporary search highlight in the reader bridge
        NotificationCenter.default.post(name: .searchHighlightClear, object: nil)

        let query = trimmedQuery
        guard sourceUnavailableReason == nil, !query.isEmpty else { return }

        // Debounced search
        searchTask = Task { [weak self, debounceInterval] in
            do {
                try await Task.sleep(for: debounceInterval)
            } catch {
                return // Cancelled
            }
            _ = await self?.performSearch(query: query, page: 0,
                appendResults: false, generation: request)
        }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func beginRequest() -> UInt64 {
        cancelPendingSearch()
        currentPage = 0
        results = []
        totalEstimate = nil
        hasMore = false
        errorMessage = nil
        hasSearched = false
        return requestGeneration
    }

    private func performSearch(query: String, page requestedPage: Int,
                               appendResults: Bool, generation: UInt64) async -> Bool {
        guard sourceUnavailableReason == nil, !Task.isCancelled, generation == requestGeneration,
              !query.isEmpty, trimmedQuery == query else { return false }

        isSearching = true
        errorMessage = nil
        defer { if generation == requestGeneration { isSearching = false } }

        do {
            let page: SearchResultPage
            if let livePDFSearch, pdfSearchMode != .indexed {
                page = try await livePDFSearch(query, pdfSearchMode, requestedPage, pageSize)
            } else {
                page = try await searchService.search(
                    query: query,
                    bookFingerprint: bookFingerprint,
                    page: requestedPage,
                    pageSize: pageSize
                )
            }

            guard sourceUnavailableReason == nil, !Task.isCancelled, generation == requestGeneration,
                  trimmedQuery == query else { return false }

            if appendResults {
                results.append(contentsOf: page.results)
            } else {
                results = page.results
            }
            hasMore = page.hasMore
            totalEstimate = page.totalEstimate
            hasSearched = true
            currentPage = requestedPage
            return true
        } catch {
            guard sourceUnavailableReason == nil, !Task.isCancelled, generation == requestGeneration,
                  trimmedQuery == query else { return false }
            if !(error is CancellationError) {
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? error.localizedDescription
            }
            return false
        }
    }
}
