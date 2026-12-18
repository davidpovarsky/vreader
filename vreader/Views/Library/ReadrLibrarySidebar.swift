// Readr LibraryShellView (acfa21a) destination projection. Both compact
// commands and Yuedu's native TabSections consume these same live records.
import NookKit
import SwiftUI

enum ReadrLibraryDestination: Hashable {
    case home, allBooks, books, pdfs, finished, notes, articles
    case sourceIndex, bookSources, settings, search
    case hebrewBooks, catalog(UUID), filter(LibraryFilter)

    func includes(_ book: LibraryBookItem) -> Bool {
        switch self {
        case .books: return book.format.lowercased() != "pdf"
        case .pdfs: return book.format.lowercased() == "pdf"
        case .finished: return book.readingProgressState == .finished
        default: return true
        }
    }
}

struct LibraryDestinationGroup: Identifiable {
    let title: String
    let items: [Entry]
    var id: String { title }

    struct Entry: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let route: RootRoute
        let count: Int?

        init(_ key: String, _ title: String, _ symbol: String, _ route: RootRoute, _ count: Int? = nil) {
            id = "readrSidebar" + key
            self.title = title
            self.symbol = symbol
            self.route = route
            self.count = count
        }
    }
}

extension LibraryView {
    var destinationGroups: [LibraryDestinationGroup] {
        typealias Entry = LibraryDestinationGroup.Entry
        let books = viewModel.books
        let pdfCount = books.filter(ReadrLibraryDestination.pdfs.includes).count
        let catalogs = savedOPDSCatalogs.map {
            Entry("Catalog_" + $0.id.uuidString, $0.name, "globe", .detail(.catalog($0.id)))
        }
        let collections = collectionRecords.map {
            Entry("Collection_" + $0.name, $0.name, "folder", .detail(.filter(.collection($0.name))), $0.bookCount)
        }
        return [
            .init(title: String(localized: "Library"), items: [
                Entry("Library", String(localized: "All Books"), "books.vertical", .detail(.allBooks), books.count),
                Entry("Books", String(localized: "Books"), "book", .detail(.books), books.count - pdfCount),
                Entry("PDFs", String(localized: "PDFs"), "doc.text", .detail(.pdfs), pdfCount),
                Entry("Articles", String(localized: "Articles"), "newspaper", .detail(.articles), ReaderStore.shared.count(for: .all)),
                Entry("Finished", String(localized: "Finished"), "checkmark.circle", .detail(.finished),
                      books.filter(ReadrLibraryDestination.finished.includes).count)
            ]),
            .init(title: String(localized: "Notes"), items: [
                Entry("Notes", String(localized: "Highlights & Notes"), "highlighter", .detail(.notes), annotationCount)
            ]),
            .init(title: String(localized: "Sources"), items: [
                Entry("HebrewBooks", String(localized: "HebrewBooks"), "book.closed", .detail(.hebrewBooks)),
                Entry("Catalogs", String(localized: "OPDS Catalogs"), "globe", .catalogs),
                Entry("BookSources", String(localized: "Legado Book Sources"), "books.vertical", .detail(.bookSources))
            ] + catalogs),
            .init(title: String(localized: "Collections"), items: [
                Entry("ManageCollections", String(localized: "Manage Collections"), "folder.badge.gearshape", .manageCollections)
            ] + collections)
        ]
    }

    @ToolbarContentBuilder var compactDestinations: some ToolbarContent {
        if usesCompactRoutes {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    ForEach(destinationGroups) { group in
                        Section(group.title) {
                            ForEach(group.items) { item in
                                Button { selectRootTab(item.route) } label: {
                                    Label(item.title, systemImage: item.symbol)
                                }
                                .accessibilityIdentifier(item.id)
                            }
                        }
                    }
                    Section("Hanlin AI") {
                        Button("AI provider settings") { isShowingSettings = true }
                            .accessibilityIdentifier("readrSidebarSettings")
                        chatAction
                    }
                } label: {
                    Label("Browse", systemImage: "rectangle.grid.1x2")
                }
                .accessibilityIdentifier("yueduCompactDestinations")
            }
        }
    }

    @ViewBuilder private var chatAction: some View {
        if isAIChatAvailable {
            Button { isShowingAIChat = true } label: { Label("AI Chat", systemImage: "bubble.left") }
                .accessibilityIdentifier("readrSidebarAI")
        }
    }

    var providerFooter: some View {
        VStack(spacing: 0) {
            chatAction
            providerStatus
        }
    }

    private var providerStatus: some View {
        Button(action: { isShowingSettings = true }) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Hanlin AI").fontWeight(.semibold)
                    Text(activeProvider.map { $0.model.isEmpty ? $0.name : $0.model }
                         ?? "No model connected")
                        .foregroundStyle(ReadrDesign.muted)
                    Text(activeProvider == nil ? "Set up in Settings" :
                            (AIConsentManager().hasConsent ? "AI data sharing enabled" : "AI data sharing off"))
                        .foregroundStyle(ReadrDesign.faint)
                }
                .readrSans(11, relativeTo: .caption)
                .lineLimit(2)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ReadrDesign.faint)
            }
            .padding(.horizontal, 22)
            .padding(.top, 12).padding(.bottom, 10)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(ReadrDesign.canvas)
        .overlay(alignment: .top) { ReadrDesign.line.frame(height: 1) }
        .accessibilityHint("AI provider settings")
        .accessibilityIdentifier("readrSidebarSettings")
    }
}
