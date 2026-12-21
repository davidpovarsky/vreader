// Purpose: Feature #60 WI-9 — the sheet / alert / importer modifier
// chain for the re-skinned `LibraryView`. Extracted into a dedicated
// `ViewModifier` because applying all of these inline pushes the
// `LibraryView` body past the Swift type-checker's complexity ceiling.
//
// Behavior is preserved verbatim from the pre-#60 `LibraryView`: the
// delete-confirmation alert, the error alert, the Info / Share /
// Download / Settings / AI-chat / OPDS-catalog / collections sheets,
// the `.fileImporter`, the custom-cover picker (feature #61 WI-2 — now
// driven by `CoverPickCoordinator` via `.coverPicker`), and the
// OPDS-download notification observer that re-imports a downloaded
// catalog book.
//
// @coordinates-with: LibraryView.swift, LibraryViewModel.swift,
//   BookInfoSheet.swift, ShareSheet.swift, BookDownloadSheet.swift,
//   SettingsView.swift, AIChatView.swift, OPDSCatalogListView.swift,
//   YueduShelf/ShelfGroupSheet.swift, CoverPickCoordinator.swift

import SwiftUI

/// The sheet / alert / importer chain for the re-skinned `LibraryView`.
struct LibraryViewSheets: ViewModifier {
    let viewModel: LibraryViewModel

    @Binding var bookToDelete: LibraryBookItem?
    @Binding var bookForInfo: LibraryBookItem?
    @Binding var bookToShare: LibraryBookItem?
    @Binding var bookForDownloadSheet: LibraryBookItem?
    @Binding var isShowingImporter: Bool
    @Binding var isShowingSettings: Bool
    @Binding var isShowingAIChat: Bool
    @Binding var isShowingOPDSCatalogs: Bool
    @Binding var isShowingCollections: Bool
    @Binding var collectionAssignment: CollectionAssignment?
    let collectionRecords: [CollectionRecord]
    let collectionActions: CollectionActions
    let saveBookInfo: (BookInfoEdit, LibraryBookItem) async throws -> Void
    /// Coordinates the custom-cover PhotosPicker flow (feature #61 WI-2).
    let coverPickCoordinator: CoverPickCoordinator
    @State private var navonConversation: UUID?

    struct CollectionActions {
        let add: (Set<String>, String) -> Void
        let create: (String) -> Void
        let rename: (String, String) -> Void
        let dissolve: (String) -> Void
        let open: (String) -> Void
    }

    func body(content: Content) -> some View {
        content
            .modifier(LibraryAlerts(
                viewModel: viewModel,
                bookToDelete: $bookToDelete
            ))
            .sheet(item: $bookForInfo) { book in
                BookInfoSheet(
                    book: book, allCollections: collectionRecords.map(\.name),
                    onCoverChange: { coverPickCoordinator.bumpCoverVersion() },
                    onSave: { try await saveBookInfo($0, book) }
                )
            }
            .sheet(item: $bookToShare) { book in
                ShareSheet(book: book)
            }
            .sheet(item: $bookForDownloadSheet) { book in
                BookDownloadSheet(book: book, presentedBook: $bookForDownloadSheet)
            }
            .sheet(isPresented: $isShowingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $isShowingAIChat) {
                aiChatSheet
            }
            .sheet(isPresented: $isShowingOPDSCatalogs) {
                opdsCatalogsSheet
            }
            .sheet(isPresented: $isShowingCollections) {
                collectionsSheet
            }
            .sheet(item: $collectionAssignment) { assignment in
                BookshelfAddToGroupSheet(
                    groups: collectionRecords,
                    onCreate: { collectionActions.add(assignment.keys, $0) },
                    onChoose: { collectionActions.add(assignment.keys, $0) }
                )
            }
            .onReceive(NotificationCenter.default.publisher(for: .opdsBookDownloaded)) { notification in
                if let url = notification.userInfo?["url"] as? URL {
                    Task { await viewModel.importFiles([url]) }
                }
            }
            .fileImporter(
                isPresented: $isShowingImporter,
                allowedContentTypes: LibraryView.importableTypes,
                allowsMultipleSelection: true,
                onCompletion: { result in
                    isShowingImporter = false
                    switch result {
                    case .success(let urls):
                        Task { await viewModel.importFiles(urls) }
                    case .failure(let error):
                        viewModel.setError(ErrorMessageAuditor.sanitize(error))
                    }
                },
                onCancellation: {
                    isShowingImporter = false
                }
            )
            .coverPicker(coverPickCoordinator)
    }

    // MARK: - Sheets

    private var aiChatSheet: some View {
        NavigationStack {
            NavonConversationDestination(conversation: $navonConversation, allowsRead: { isShowingAIChat }, validate: {
                guard isShowingAIChat else { throw NavonBoundary.staleSource }
            })
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") {
                            isShowingAIChat = false
                        }
                        .accessibilityIdentifier("aiChatDoneButton")
                    }
                }
        }
    }

    // Kept for the legacy contrast fixture. The SDK owns the live surface.
    static var generalChatTheme: ReaderThemeV2 { .paper }

    private var opdsCatalogsSheet: some View {
        NavigationStack {
            OPDSCatalogListView()
                .navigationTitle("OPDS Catalogs")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") {
                            isShowingOPDSCatalogs = false
                        }
                        .accessibilityIdentifier("opdsCatalogsDoneButton")
                    }
                }
        }
    }

    private var collectionsSheet: some View {
        BookshelfAddToGroupSheet(
            groups: collectionRecords,
            management: .init(onRename: collectionActions.rename, onDissolve: collectionActions.dissolve),
            onCreate: collectionActions.create,
            onChoose: collectionActions.open
        )
    }
}

/// The delete-confirmation + error alerts — split into its own
/// modifier so the sheet chain above stays under the type-check ceiling.
private struct LibraryAlerts: ViewModifier {
    let viewModel: LibraryViewModel
    @Binding var bookToDelete: LibraryBookItem?

    func body(content: Content) -> some View {
        content
            .alert("Error", isPresented: hasError) {
                Button("OK") { viewModel.clearError() }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .alert(
                "Delete Book",
                isPresented: .init(
                    get: { bookToDelete != nil },
                    set: { if !$0 { bookToDelete = nil } }
                )
            ) {
                Button("Cancel", role: .cancel) { bookToDelete = nil }
                Button("Delete", role: .destructive) {
                    if let book = bookToDelete {
                        let key = book.fingerprintKey
                        bookToDelete = nil
                        Task { await viewModel.deleteBook(fingerprintKey: key) }
                    }
                }
            } message: {
                if let book = bookToDelete {
                    Text("Are you sure you want to delete \"\(book.title)\"? This cannot be undone.")
                }
            }
    }

    private var hasError: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.clearError() } }
        )
    }
}
