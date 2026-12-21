// All VReader observers, sheets, cached AI state and file-opening gates remain
// on this shared shell, independent of size class and selected sidebar route.
import SwiftUI
import NookReaderUI
import NookKit
import SwiftData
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
    @State var isShowingOPDSCatalogs = false
    // A second stored selection rendered the previous catalog for one
    // transaction in the newly selected Library tab and fetched page one.
    var homeSourceSelection: HomeSourceSelection {
        switch sidebarSelection {
        case .hebrewBooks: return .hebrewBooks
        case .catalog(let id): return .catalog(id)
        default: return .library
        }
    }
    @State var isShowingCollections = false
    @State var activeFilter: LibraryFilter = .allBooks
    @State var searchQuery = ""
    @State var isSearchVisible = false
    /// While the home is edited its own Done and + take the bar, as upstream.
    @State var isEditingHome = false
    @State var collectionRecords: [CollectionRecord] = []
    @State var allTags: [String] = []
    @State var allSeries: [String] = []
    @State var booksWithUpdates: Set<String> = []
    @State var coverPickCoordinator = CoverPickCoordinator()
    @State var translationProgressByBook: [String: BookTranslationProgress] = [:]
    @State var navigationPath = NavigationPath()
    @State var isPushingReader = false
    @State var sidebarSelection: ReadrLibraryDestination? = .home
    @AppStorage(ArticleInterface.storageKey) private var storedArticleInterface: ArticleInterface = .yuedu
    /// A stored choice that is not offered now opens Yuedu; the stored value is kept.
    var articleInterface: ArticleInterface { storedArticleInterface.presented }
    @State var articleReturnDestination: ReadrLibraryDestination = .home
    @State var articleNavigation = ArticleWorkspaceNavigation()
    @State var explorePosition = ScrollPosition()
    @State var sourcePosition = ScrollPosition()
    @FocusState var librarySearchFocused: Bool
    @State var sidebarPresented = false
    @State var tabCustomization = TabViewCustomization()
    @StateObject var rootTabBar = RootTabBarVisibility()
    @State var libraryTabDestination: ReadrLibraryDestination = .allBooks
    @State var routeQueries: [ReadrLibraryDestination: String] = [:]
    @State var routeSearchBars: Set<ReadrLibraryDestination> = []
    @State var routeAnchors: [ReadrLibraryDestination: String] = [:]
    @State var annotationCount: Int?
    @State var selectedNotesBookKey: String?
    let syncMonitor: SyncStatusMonitor?

    init(viewModel: LibraryViewModel, syncMonitor: SyncStatusMonitor? = nil) {
        _viewModel = State(initialValue: viewModel)
        self.syncMonitor = syncMonitor
    }

    var body: some View {
        Group {
            if sidebarSelection == .articles && articleInterface != .yuedu {
                ArticleWorkspace(navigation: articleNavigation) {
                    sidebarSelection = articleReturnDestination
                }
            } else {
                visibleTabsTabView
                .iPadAdaptiveRootTabStyle()
                .tabViewCustomization($tabCustomization)
                // iPadOS can keep the last sidebarOnly choice in the tab strip.
                // Scope secondary TabSections to the native sidebar's own lifetime.
                .tabViewSidebarFooter {
                    providerFooter
                        .background { SidebarPlacementReader(presented: $sidebarPresented) }
                }
                .overlay(alignment: .topLeading) { RootTabSidebarGate(visibility: rootTabBar) }
                .environment(\.rootTabBarVisibility, rootTabBar)
                // Classic Yuedu has no tint override. The readers keep theirs (ContentView).
                .background(DSColor.groupedBackground)
            }
        }
        .task {
            RSSSourceRuleAdapter.install(into: ReaderStore.shared, context: modelContext)
            await CatalogTransientStore.waitForLaunchCleanup()
            await viewModel.loadBooks()
            let persistence = PersistenceActor(modelContainer: modelContext.container)
            collectionRecords = (try? await persistence.fetchAllCollections()) ?? []
        }
        .onChange(of: navigationPath) { _, newPath in
            if newPath.isEmpty { isPushingReader = false }
            else {
                // These pages have stacks of their own; a reader opens on the library's.
                switch sidebarSelection {
                case .settings, .articles, .sourceIndex, .bookSources, .hebrewBooks, .catalog:
                    sidebarSelection = .allBooks
                default: break
                }
            }
        }
        .onChange(of: sidebarSelection) { old, selection in
            guard let selection else { return }
            if selection == .articles {
                articleReturnDestination = old ?? .home
            }
            if let old {
                routeQueries[old] = searchQuery
                if isSearchVisible { routeSearchBars.insert(old) }
                else { routeSearchBars.remove(old) }
            }
            searchQuery = routeQueries[selection] ?? ""
            isSearchVisible = routeSearchBars.contains(selection)
            applySidebarSelection(selection)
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
            coverPickCoordinator: coverPickCoordinator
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

    var contentInset: CGFloat { horizontalSizeClass == .compact ? 20 : 32 }

    var collectionFilterBinding: Binding<LibraryFilter> {
        Binding(get: { activeFilter }, set: { filter in
            activeFilter = filter
            sidebarSelection = filter == .allBooks ? .allBooks : .filter(filter)
        })
    }

    var sourceSelectionBinding: Binding<HomeSourceSelection> {
        Binding(get: { homeSourceSelection }, set: { source in
            switch source {
            case .library:
                sidebarSelection = activeFilter == .allBooks ? .allBooks : .filter(activeFilter)
            case .hebrewBooks: sidebarSelection = .hebrewBooks
            case .catalog(let id): sidebarSelection = .catalog(id)
            }
        })
    }

    func applySidebarSelection(_ selection: ReadrLibraryDestination) {
        // Preserve the last library scope regardless of the entry point
        // (sidebar, compact Browse menu, Explore or the filter sheet).
        switch selection {
        case .allBooks, .books, .pdfs, .finished, .filter:
            libraryTabDestination = selection
        default: break
        }
        switch selection {
        case .hebrewBooks, .catalog: break
        default:
            if case .filter(let filter) = selection { activeFilter = filter }
            else { activeFilter = .allBooks }
        }
    }
}

// SwiftUI remounts the footer when a TabSection changes. Its disappearance
// alone is therefore not a close event. Read the public placement after the
// transaction, using only the controller belonging to this footer's window.
private struct SidebarPlacementReader: UIViewRepresentable {
    @Binding var presented: Bool

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.placement = $presented
    }

    final class Probe: UIView {
        var placement: Binding<Bool>?

        override func willMove(toWindow next: UIWindow?) {
            super.willMove(toWindow: next)
            guard let sceneWindow = next ?? window, let placement else { return }
            DispatchQueue.main.async { [weak sceneWindow] in
                guard let root = sceneWindow?.rootViewController,
                      let tabs = UITabBarController.first(in: root) else { return }
                let visible = !tabs.sidebar.isHidden
                if placement.wrappedValue != visible { placement.wrappedValue = visible }
            }
        }
    }
}
