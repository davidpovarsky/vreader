// Readr LibraryShell: one native source-list sidebar and one stable detail stack.
// All VReader observers, sheets, cached AI state and file-opening gates remain
// on this shared shell, independent of size class and selected sidebar route.
import SwiftUI
import NookReaderUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State var viewModel: LibraryViewModel
    @State var bookToDelete: LibraryBookItem?
    @State var bookForInfo: LibraryBookItem?
    @State var bookToShare: LibraryBookItem?
    @State var bookForDownloadSheet: LibraryBookItem?
    @State var isShowingImporter = false
    @State var isShowingSettings = false
    @State var isShowingAIChat = false
    // Bug93: retain the same general-chat VM through sheet/route changes.
    @State var generalChatVM: AIChatViewModel?
    @State var isShowingOPDSCatalogs = false
    @State var homeSourceSelection: HomeSourceSelection = .library
    @State var isShowingCollections = false
    @State var activeFilter: LibraryFilter = .allBooks
    @State var searchQuery = ""
    @State var isSearchVisible = false
    @State var collectionRecords: [CollectionRecord] = []
    @State var allTags: [String] = []
    @State var allSeries: [String] = []
    @State var booksWithUpdates: Set<String> = []
    @State var coverPickCoordinator = CoverPickCoordinator()
    @State var translationProgressByBook: [String: BookTranslationProgress] = [:]
    @State var navigationPath = NavigationPath()
    @State var isPushingReader = false
    @State var sidebarSelection: ReadrLibraryDestination? = .home
    @State var columnVisibility: NavigationSplitViewVisibility = .all
    @State var preferredCompactColumn: NavigationSplitViewColumn = .detail
    @State var activeProvider: ProviderProfile?
    @State var annotationCount: Int?
    @State var selectedNotesBookKey: String?
    let syncMonitor: SyncStatusMonitor?

    init(viewModel: LibraryViewModel, syncMonitor: SyncStatusMonitor? = nil) {
        _viewModel = State(initialValue: viewModel)
        self.syncMonitor = syncMonitor
    }

    var body: some View {
        NavigationSplitView(
            columnVisibility: $columnVisibility,
            preferredCompactColumn: $preferredCompactColumn
        ) {
            ReadrLibrarySidebar(
                selection: $sidebarSelection,
                books: viewModel.books,
                catalogs: savedOPDSCatalogs,
                collections: collectionRecords,
                annotationCount: annotationCount,
                activeProvider: activeProvider,
                onSettings: { isShowingSettings = true },
                onCollections: { openCollections() },
                onCatalogs: { isShowingOPDSCatalogs = true },
                onAI: isAIChatAvailable ? { isShowingAIChat = true } : nil
            )
            .searchable(text: $searchQuery, prompt: "Title or author")
        } detail: {
            if sidebarSelection == .articles {
                NavigationStack {
                    ArticleWorkspace(onExitToLibrary: { sidebarSelection = .home })
                }
            } else {
                NavigationStack(path: $navigationPath) {
                    libraryDetailRoot
                        .navigationTitle("")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(ReadrDesign.canvas, for: .navigationBar)
                        .navigationDestination(for: LibraryBookItem.self) { book in
                            ReaderContainerView(book: book)
                        }
                        .navigationDestination(for: ReadrCatalogReaderRoute.self) { route in
                            CatalogTransientReaderView(book: route.book, isTransient: route.isTransient)
                        }
                        .refreshable {
                            await viewModel.refresh()
                            await checkForBookSourceUpdates()
                        }
                }
            }
        }
        .background(ReadrDesign.canvas)
        .tint(ReadrDesign.ink)
        .task {
            await viewModel.loadBooks()
            let persistence = PersistenceActor(modelContainer: modelContext.container)
            collectionRecords = (try? await persistence.fetchAllCollections()) ?? []
        }
        .task(id: isShowingSettings) {
            if !isShowingSettings {
                activeProvider = await ProviderProfileStore.shared.activeProfileSnapshot()
            }
        }
        .onChange(of: navigationPath) { _, newPath in
            if newPath.isEmpty { isPushingReader = false }
            else { preferredCompactColumn = .detail }
        }
        .onChange(of: sidebarSelection) { _, selection in
            guard let selection else { return }
            applySidebarSelection(selection)
            preferredCompactColumn = .detail
        }
        .onChange(of: homeSourceSelection) { _, _ in
            isSearchVisible = false
            searchQuery = ""
        }
        .onChange(of: viewModel.isEmpty) { _, isEmpty in
            if isEmpty {
                isSearchVisible = false
                searchQuery = ""
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationsDidChange)) { _ in
            // Counts are loaded by the actual Notes review. Do not retain a
            // stale sidebar badge after annotations change in a reader.
            annotationCount = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .libraryBookDidDelete)) { _ in
            annotationCount = nil
        }
        .onReceive(NotificationCenter.default.publisher(
            for: .readerBookTranslationProgressDidChange)) { notification in
            guard let key = notification.userInfo?["fingerprintKey"] as? String,
                  let completed = notification.userInfo?["completed"] as? Int,
                  let total = notification.userInfo?["total"] as? Int,
                  let phaseRaw = notification.userInfo?["phase"] as? String,
                  let phase = BookTranslationProgress.Phase(rawValue: phaseRaw)
            else { return }
            translationProgressByBook[key] = BookTranslationProgress(
                phase: phase, completed: completed, total: total)
        }
        .modifier(LibraryViewObservers(
            viewModel: viewModel,
            bookForDownloadSheet: $bookForDownloadSheet,
            isPushingReader: $isPushingReader,
            navigationPath: $navigationPath
        ))
        .modifier(LibraryViewSheets(
            viewModel: viewModel,
            bookToDelete: $bookToDelete,
            bookForInfo: $bookForInfo,
            bookToShare: $bookToShare,
            bookForDownloadSheet: $bookForDownloadSheet,
            isShowingImporter: $isShowingImporter,
            isShowingSettings: $isShowingSettings,
            isShowingAIChat: $isShowingAIChat,
            isShowingOPDSCatalogs: $isShowingOPDSCatalogs,
            isShowingCollections: $isShowingCollections,
            activeFilter: collectionFilterBinding,
            collectionRecords: $collectionRecords,
            allTags: $allTags,
            allSeries: $allSeries,
            coverPickCoordinator: coverPickCoordinator,
            resolvedGeneralChatVM: resolvedGeneralChatVM
        ))
    }

    static let importableTypes: [UTType] = {
        var types: [UTType] = [.epub, .pdf, .plainText]
        if let md = UTType("net.daringfireball.markdown") {
            types.append(md)
        }
        // AZW3/MOBI — no system UTType, use generic binary data.
        if let mobi = UTType("com.amazon.mobi8-ebook") {
            types.append(mobi)
        }
        // Accept generic data so .azw3/.mobi/.azw aren't filtered out
        types.append(.data)
        return types
    }()

    var savedOPDSCatalogs: [OPDSSavedCatalog] { HomeCatalogStore.loadCatalogs() }

    var containerModel: LibraryContainerModel {
        LibraryContainerModel(searchQuery: searchQuery, activeFilter: activeFilter)
    }

    var displayedBooks: [LibraryBookItem] {
        containerModel.matchingBooks(in: viewModel.books).filter {
            (sidebarSelection ?? .home).includes($0)
        }
    }

    var contentInset: CGFloat { horizontalSizeClass == .compact ? 20 : 36 }

    var collectionFilterBinding: Binding<LibraryFilter> {
        Binding(get: { activeFilter }, set: { filter in
            activeFilter = filter
            homeSourceSelection = .library
            sidebarSelection = filter == .allBooks ? .allBooks : .filter(filter)
        })
    }

    var sourceSelectionBinding: Binding<HomeSourceSelection> {
        Binding(get: { homeSourceSelection }, set: { source in
            homeSourceSelection = source
            switch source {
            case .library:
                sidebarSelection = activeFilter == .allBooks ? .allBooks : .filter(activeFilter)
            case .hebrewBooks: sidebarSelection = .hebrewBooks
            case .catalog(let id): sidebarSelection = .catalog(id)
            }
        })
    }

    func applySidebarSelection(_ selection: ReadrLibraryDestination) {
        switch selection {
        case .hebrewBooks: homeSourceSelection = .hebrewBooks
        case .catalog(let id): homeSourceSelection = .catalog(id)
        default:
            homeSourceSelection = .library
            if case .filter(let filter) = selection { activeFilter = filter }
            else { activeFilter = .allBooks }
        }
    }
}
