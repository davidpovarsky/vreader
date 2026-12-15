// Native iOS List(selection:) from Readr LibraryShellView (acfa21a).
// VReader's extra source, collection and AI routes extend the same source list.
import SwiftUI

enum ReadrLibraryDestination: Hashable {
    case home, allBooks, books, pdfs, finished, notes, articles
    case sourceIndex, settings, search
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

struct ReadrLibrarySidebar: View {
    @Binding var selection: ReadrLibraryDestination?
    let books: [LibraryBookItem]
    let catalogs: [OPDSSavedCatalog]
    let collections: [CollectionRecord]
    let annotationCount: Int?
    let activeProvider: ProviderProfile?
    let onSettings: () -> Void
    let onCollections: () -> Void
    let onCatalogs: () -> Void
    let onAI: (() -> Void)?

    var body: some View {
        List(selection: $selection) {
            Label("Home", systemImage: "house")
                .tag(ReadrLibraryDestination.home)
                .accessibilityIdentifier("readrSidebarHome")
            Section("Library") {
                Label("All Books", systemImage: "books.vertical")
                    .badge(books.count)
                    .tag(ReadrLibraryDestination.allBooks)
                    .accessibilityIdentifier("readrSidebarLibrary")
                Label("Books", systemImage: "book")
                    .badge(books.filter { $0.format.lowercased() != "pdf" }.count)
                    .tag(ReadrLibraryDestination.books)
                    .accessibilityIdentifier("readrSidebarBooks")
                Label("PDFs", systemImage: "doc.text")
                    .badge(books.filter { $0.format.lowercased() == "pdf" }.count)
                    .tag(ReadrLibraryDestination.pdfs)
                    .accessibilityIdentifier("readrSidebarPDFs")
                Label("Articles", systemImage: "newspaper")
                    .tag(ReadrLibraryDestination.articles)
                    .accessibilityIdentifier("readrSidebarArticles")
                Label("Finished", systemImage: "checkmark.circle")
                    .badge(books.filter { $0.readingProgressState == .finished }.count)
                    .tag(ReadrLibraryDestination.finished)
                    .accessibilityIdentifier("readrSidebarFinished")
            }
            Section("Notes") {
                Label("Highlights & Notes", systemImage: "highlighter")
                    .badge(annotationCount.map { Text($0.formatted()) })
                    .tag(ReadrLibraryDestination.notes)
                    .accessibilityIdentifier("readrSidebarNotes")
            }
            Section("Sources") {
                Label("HebrewBooks", systemImage: "book.closed")
                    .tag(ReadrLibraryDestination.hebrewBooks)
                    .accessibilityIdentifier("readrSidebarHebrewBooks")
                ForEach(catalogs) { catalog in
                    Label(catalog.name, systemImage: "globe")
                        .tag(ReadrLibraryDestination.catalog(catalog.id))
                        .accessibilityIdentifier("readrSidebarCatalog_\(catalog.id)")
                }
                Button(action: onCatalogs) {
                    Label("OPDS Catalogs", systemImage: "globe")
                }
                .accessibilityIdentifier("readrSidebarCatalogs")
            }
            Section("Collections") {
                ForEach(collections, id: \.name) { collection in
                    Label(collection.name, systemImage: "folder")
                        .badge(collection.bookCount)
                        .tag(ReadrLibraryDestination.filter(.collection(collection.name)))
                        .accessibilityIdentifier("readrSidebarCollection_\(collection.name)")
                }
                Button(action: onCollections) {
                    Label("Manage Collections", systemImage: "folder.badge.gearshape")
                }
                .accessibilityIdentifier("readrSidebarManageCollections")
            }
            if let onAI {
                Section {
                    Button(action: onAI) {
                        Label {
                            Text("AI Chat")
                        } icon: {
                            Text(ReadrDesign.aiGlyph).font(.system(size: 19, design: .serif))
                        }
                        .foregroundStyle(ReadrDesign.iris)
                    }
                    .accessibilityIdentifier("readrSidebarAI")
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(ReadrDesign.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) { providerFooter }
        .navigationTitle("VReader")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrLibrarySidebar")
    }

    private var providerFooter: some View {
        Button(action: onSettings) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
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
        .accessibilityLabel("AI provider settings")
        .accessibilityIdentifier("readrSidebarSettings")
    }
}
