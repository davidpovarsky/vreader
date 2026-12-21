// Purpose: Feature #91 WI-8b — assemble the AIToolRegistry for an agentic chat
// turn from the open book's context + the production backends. Pure assembly: the
// current-book search tool is included only when a book is open; the library tools
// always are. The AIChatViewModel passes the resulting registry into the
// AgenticChatDriver.
//
// @coordinates-with: AIToolRegistry.swift, SearchCurrentBookTool.swift,
//   SearchOtherBooksTool.swift, GetBookContentTool.swift,
//   LibrarySearchBackendAdapter.swift, BookContentProviderAdapter.swift,
//   AIChatViewModel.swift (the WI-8 consumer),
//   dev-docs/plans/20260603-feature-91-agentic-tool-calling.md (WI-8)

import Foundation

enum AgenticToolRegistryBuilder {

    /// Build the read-only tool registry for a chat turn.
    /// - `currentBook` / `currentBookSearch`: the open book's fingerprint + its live
    ///   (already-indexed) search service — when both are present, `search_current_book`
    ///   is offered. General (no-book) chat omits it.
    /// - `libraryBackend`: powers `search_other_books` (the whole library, excluding
    ///   the open book).
    /// - `contentProvider`: powers `get_book_content` (fetch a book's text by title).
    static func build(
        currentBook: DocumentFingerprint?,
        currentBookSearch: (any SearchProviding)?,
        libraryBackend: any LibrarySearchBackend,
        contentProvider: any BookContentProvider,
        authorizationGate: AIAgentToolExecutionGate,
        readerContext: (any AIReaderToolContextProviding)? = nil,
        annotationStore: (any AIAnnotationReading)? = nil,
        navigationRouter: (any AIReaderNavigationRouting)? = nil,
        annotationCoordinator: AIAnnotationMutationCoordinator? = nil,
        semanticSearchService: SemanticSearchService? = nil,
        ocrService: (any PDFOCRServicing)? = nil,
        pdfFacade: (any AIPDFDocumentFacading)? = nil,
        mcpAdapters: [MCPToolAdapter] = []
    ) -> AIToolRegistry {
        var tools: [any AITool] = []

        if let currentBook, let currentBookSearch, let readerContext {
            tools.append(SearchCurrentBookTool(
                search: currentBookSearch,
                bookFingerprint: currentBook,
                authorizationGate: authorizationGate,
                readerContext: readerContext
            ))
        }
        tools.append(SearchOtherBooksTool(
            backend: libraryBackend,
            currentBookFingerprintKey: currentBook?.canonicalKey,
            authorizationGate: authorizationGate
        ))
        tools.append(GetBookContentTool(
            provider: contentProvider,
            authorizationGate: authorizationGate,
            readerContext: readerContext
        ))
        // Feature #97: enumerate the library (shares the same `libraryBackend` as
        // search_other_books — no new dependency).
        tools.append(ListLibraryTool(
            backend: libraryBackend,
            currentBookFingerprintKey: currentBook?.canonicalKey,
            authorizationGate: authorizationGate
        ))

        if let readerContext {
            tools.append(GetCurrentLocationTool(
                context: readerContext, authorizationGate: authorizationGate
            ))
            tools.append(GetCurrentContextTool(
                context: readerContext, authorizationGate: authorizationGate
            ))
            tools.append(GetCurrentChapterTool(
                context: readerContext, authorizationGate: authorizationGate
            ))
            tools.append(GetTableOfContentsTool(
                context: readerContext, authorizationGate: authorizationGate
            ))
            if let annotationStore {
                tools.append(SearchAnnotationsTool(
                    store: annotationStore,
                    bookResolver: contentProvider,
                    readerContext: readerContext,
                    authorizationGate: authorizationGate
                ))
                tools.append(GetAnnotationsTool(
                    store: annotationStore,
                    bookResolver: contentProvider,
                    readerContext: readerContext,
                    authorizationGate: authorizationGate
                ))
            }
            if let navigationRouter {
                tools.append(OpenLocationTool(
                    context: readerContext,
                    router: navigationRouter,
                    authorizationGate: authorizationGate
                ))
            }
        }
        if let navigationRouter {
            tools.append(OpenBookTool(
                bookResolver: contentProvider,
                router: navigationRouter,
                authorizationGate: authorizationGate
            ))
        }

        AIAgentToolRegistryComposer.compose(
            into: &tools,
            currentBook: currentBook,
            authorizationGate: authorizationGate,
            readerContext: readerContext,
            annotationCoordinator: annotationCoordinator,
            semanticSearchService: semanticSearchService,
            currentBookSearch: currentBookSearch,
            libraryBackend: libraryBackend,
            ocrService: ocrService,
            pdfFacade: pdfFacade,
            mcpAdapters: mcpAdapters
        )

        return AIToolRegistry(tools)
    }

    /// The strict persistent index, opened off the main actor.
    static func openIndex() async throws -> SearchIndexStore {
        try await Task.detached { try PersistentSearchIndex.makeStoreStrict() }.value
    }

    /// Full-text search over one book, or nil while its persisted index is missing or stale.
    static func currentBookSearch(_ fingerprint: DocumentFingerprint) async throws -> (any SearchProviding)? {
        let store = try await openIndex()
        return search(SearchService(store: store), over: store, for: fingerprint)
    }

    private static func search(
        _ service: SearchService, over store: SearchIndexStore, for fingerprint: DocumentFingerprint
    ) -> (any SearchProviding)? {
        let key = fingerprint.canonicalKey
        let state = LibraryIndexState(
            isIndexed: store.isBookIndexed(fingerprintKey: key),
            requiresReindex: store.requiresReindex(fingerprintKey: key),
            segmentOffsets: store.getSegmentBaseOffsets(fingerprintKey: key),
            requiresNormalizationReindex: store.requiresNormalizationReindex(fingerprintKey: key))
        guard case .searchable(let restore) = LibraryBookSearchGate.evaluate(
            format: fingerprint.format.rawValue, state: state) else { return nil }
        if let restore { service.restoreSegmentOffsets(fingerprint: fingerprint, offsets: restore) }
        return service
    }

    /// Build the LIVE registry over the production backends: the persistent FTS
    /// store (the SAME one the reader indexes into) + the persistence actor. Async
    /// — the cold SQLite open runs OFF the main actor (Gate-4 Medium). STRICT — a
    /// store that can't open THROWS (no empty in-memory fallback that would silently
    /// lose search coverage — Gate-4 High); the caller falls back to a non-agentic
    /// chat. The composition is exercised by `build(...)`'s tests; the live
    /// construction is integration/device-verified.
    static func buildLive(
        currentBook: DocumentFingerprint?,
        library: any LibraryPersisting,
        readerContext: (any AIReaderToolContextProviding)? = nil,
        authorizationGate: AIAgentToolExecutionGate = .productionUnavailable(),
        annotationStore: (any AIAnnotationReading)? = nil,
        navigationRouter: (any AIReaderNavigationRouting)? = NotificationAIReaderNavigationRouter(),
        annotationCoordinator: AIAnnotationMutationCoordinator? = nil,
        semanticSearchService: SemanticSearchService? = nil,
        ocrService: (any PDFOCRServicing)? = nil,
        pdfFacade: (any AIPDFDocumentFacading)? = nil,
        mcpAdapters: [MCPToolAdapter] = []
    ) async throws -> AIToolRegistry {
        let store = try await openIndex()
        let search = SearchService(store: store)

        // search_current_book is only safe when the open book is searchable from the
        // persistent index — the SAME gate as search_other_books (Gate-4 High):
        // for TXT/MD, restore the segment offsets into THIS search service so hits
        // resolve (without them the locator resolver drops every hit); for an
        // ineligible / unindexed book, OMIT the tool (the model uses the library
        // tools / get_book_content instead of getting a misleading "No matches").
        let currentBookSearch: (any SearchProviding)? = currentBook.flatMap {
            Self.search(search, over: store, for: $0)
        }

        return build(
            currentBook: currentBook,
            currentBookSearch: currentBookSearch,
            libraryBackend: LibrarySearchBackendAdapter(library: library, index: store, search: search),
            contentProvider: BookContentProviderAdapter(library: library),
            authorizationGate: authorizationGate,
            readerContext: readerContext,
            annotationStore: annotationStore,
            navigationRouter: navigationRouter,
            annotationCoordinator: annotationCoordinator,
            semanticSearchService: semanticSearchService,
            ocrService: ocrService,
            pdfFacade: pdfFacade,
            mcpAdapters: mcpAdapters
        )
    }
}
