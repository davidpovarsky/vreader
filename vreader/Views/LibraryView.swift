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
    @State var isShowingAISettings = false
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
    /// Books whose menu asked for a collection.
    @State var collectionAssignment: CollectionAssignment?
    @State var searchQuery = ""
    /// The search page's answers and the book opened from it. The tab's page is taken down
    /// when another tab is chosen, so this window keeps them.
    @State var searchSession = LibrarySearchSession()
    @State var searchReader: SearchReaderRoute?
    /// While the home is edited its own Done and + take the bar, as upstream.
    @State var isEditingHome = false
    @State var collectionRecords: [CollectionRecord] = []
    @State var coverPickCoordinator = CoverPickCoordinator()
    @State var translationProgressByBook: [String: BookTranslationProgress] = [:]
    /// Each tab keeps its own pages, as upstream's tabs do.
    @State var navigationPaths: [RootTabItem: NavigationPath] = [:]
    /// The collection whose folder is open, its page the first on the library's stack.
    @State var openedFolder: String?
    /// Set with the push of a reader, until the stack takes it.
    @State var isPushingReader = false
    @State var openReader: ReaderPlace?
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
    @State var shelfAnchors = ShelfScrollAnchors()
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
        .onChange(of: navigationPaths) { _, paths in
            if paths[.bookshelf]?.isEmpty ?? true { openedFolder = nil }
            if isPushingReader {
                isPushingReader = false
                if !isReaderOnPath { openReader = ReaderPlace(tab: stackTab, depth: navigationPath.count) }
            } else if let openReader, (paths[openReader.tab]?.count ?? 0) < openReader.depth {
                self.openReader = nil
            }
            guard isReaderOnPath else { return }
            // A reader asked for from elsewhere opens on the stack, not under the search's.
            searchReader = nil
            // These pages have stacks of their own; a reader opens on the library's.
            switch sidebarSelection {
            case .settings, .articles, .sourceIndex, .bookSources, .hebrewBooks, .catalog:
                sidebarSelection = .allBooks
            default: break
            }
        }
        .onChange(of: sidebarSelection) { old, selection in
            guard let selection else { return }
            if selection == .articles {
                articleReturnDestination = old ?? .home
            }
            if let old { routeQueries[old] = searchQuery }
            searchQuery = routeQueries[selection] ?? ""
            applySidebarSelection(selection)
        }
        .onChange(of: collectionRecords) { _, records in
            // Its collection is gone, or has another name.
            if let openedFolder, !isReaderOnPath, !records.contains(where: { $0.name == openedFolder }) {
                closeFolder()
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
            navigationPath: navigationPathBinding
        ))
        // The sidebar's AI Assistant Settings: Hanlin's own page, which closes itself.
        .sheet(isPresented: $isShowingAISettings) {
            NavigationStack { NavonSettingsDestination(requiresConsent: false) }
                .accessibilityIdentifier("sidebarAISettings")
        }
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
            collectionAssignment: $collectionAssignment,
            collectionRecords: collectionRecords,
            collectionActions: LibraryViewSheets.CollectionActions(
                add: addBooks(_:toCollection:), create: createCollection, rename: renameCollection,
                dissolve: dissolveCollection,
                open: { selectRootTab(.detail(.filter(.collection($0)))) }
            ),
            saveBookInfo: saveBookInfo,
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

    var sourceSelectionBinding: Binding<HomeSourceSelection> {
        Binding(get: { homeSourceSelection }, set: { source in
            switch source {
            case .library: sidebarSelection = libraryTabDestination
            case .hebrewBooks: sidebarSelection = .hebrewBooks
            case .catalog(let id): sidebarSelection = .catalog(id)
            }
        })
    }

    func applySidebarSelection(_ selection: ReadrLibraryDestination) {
        // Preserve the last library scope regardless of the entry point
        // (sidebar, Browse, Explore or the collections sheet).
        switch selection {
        case .allBooks, .books, .pdfs, .finished, .filter:
            libraryTabDestination = selection
        default: break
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
