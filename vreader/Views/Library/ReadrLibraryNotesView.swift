// Library-wide Readr annotation review, adapted to VReader's existing records
// and HighlightsSheet. No annotation store, locator or editing engine is replaced.
import SwiftUI
import SwiftData

struct ReadrLibraryNotesView: View {
    let books: [LibraryBookItem]
    let modelContainer: ModelContainer
    @Binding var selectedBookKey: String?
    let onCountChange: (Int) -> Void
    let onNavigate: (LibraryBookItem, Locator) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var records: [String: BookNotes] = [:]
    @State private var filter: HighlightsSheetFilter = .all
    @State private var refreshRevision = 0
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var editingItem: AnnotationStreamItem?
    @State private var exportFile: AnnotationExportFile?
    @State private var exportMessage: String?

    private struct BookNotes {
        var highlights: [HighlightRecord] = []
        var notes: [AnnotationRecord] = []
        var count: Int { highlights.count + notes.count }
    }

    private var theme: ReaderThemeV2 { colorScheme == .dark ? .dark : .paper }

    /// The books that have something to show under the current filter, in the shelf's order.
    private var shownBooks: [(book: LibraryBookItem, items: [AnnotationStreamItem])] {
        books.compactMap { book in
            guard let records = records[book.fingerprintKey] else { return nil }
            let items = AnnotationStreamBuilder.stream(
                highlights: records.highlights, annotations: records.notes, filter: filter)
            return items.isEmpty ? nil
                : (book, AnnotationStreamBuilder.bookOrder(items) { _ in nil })
        }
    }
    private var hasAnnotations: Bool { records.values.contains { $0.count > 0 } }
    private var loadKey: NotesLoadKey {
        NotesLoadKey(bookKeys: books.map(\.fingerprintKey), revision: refreshRevision)
    }

    var body: some View {
        Group {
            if isLoading && records.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn’t load annotations", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Retry") { refreshRevision += 1 }
                }
            } else if !hasAnnotations {
                ContentUnavailableView {
                    Label("Nothing highlighted yet", systemImage: "highlighter")
                }
            } else {
                notesList
            }
        }
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .toolbar {
            if hasAnnotations {
                ToolbarItem(placement: .primaryAction) { AnnotationFilterMenu(filter: $filter) }
                    // Without a priority an upright iPad moves the filter into the system's overflow menu.
                    .visibilityPriority(ToolbarItemVisibilityPriority(higherThan: .high))
            }
        }
        .task(id: loadKey) { await loadRecords() }
        .sheet(item: $editingItem, onDismiss: { refreshRevision += 1 }) { item in
            ReadrLibraryAnnotationEditor(item: item, modelContainer: modelContainer, theme: theme)
        }
        .sheet(item: $exportFile) { file in
            ShareActivityView(activityItems: [file.url]).ignoresSafeArea()
        }
        .alert("Export", isPresented: Binding(
            get: { exportMessage != nil }, set: { if !$0 { exportMessage = nil } })) {
            Button("OK", role: .cancel) { exportMessage = nil }
        } message: {
            Text(exportMessage ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationsDidChange)) { _ in
            refreshRevision += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRemoved)) { _ in
            refreshRevision += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightsDidImport)) { _ in
            refreshRevision += 1
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrLibraryNotesView")
    }

    private var notesList: some View {
        ScrollViewReader { proxy in
            List {
                if shownBooks.isEmpty {
                    Text("Nothing here with this filter")
                        .foregroundStyle(DSColor.textSecondary)
                        .accessibilityIdentifier("highlightsEmptyState")
                }
                ForEach(shownBooks, id: \.book.fingerprintKey) { shown in
                    Section {
                        ForEach(shown.items) { item in row(item, in: shown.book) }
                    } header: {
                        bookHeader(shown.book, count: shown.items.count).id(shown.book.fingerprintKey)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .onChange(of: selectedBookKey, initial: true) { _, key in
                guard let key else { return }
                proxy.scrollTo(key, anchor: .top)
                selectedBookKey = nil
            }
        }
    }

    private func bookHeader(_ book: LibraryBookItem, count: Int) -> some View {
        HStack(spacing: DSSpacing.md) {
            BookCoverArtView(
                image: CustomCoverStore.loadCover(for: book.fingerprintKey),
                fingerprintKey: book.fingerprintKey, title: book.title, author: book.author,
                previewSource: book.isReadable ? .local(format: book.format) : nil
            )
            .frame(width: 32, height: 46)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .font(.headline)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2)
                Text("\(count) items")
                    .font(.subheadline)
                    .foregroundStyle(DSColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("readrNotesBook_\(book.fingerprintKey)")
            Spacer(minLength: 0)
            AnnotationExportMenu { format in Task { await export(book, format: format) } }
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
        }
        .textCase(nil)
        .padding(.vertical, 6)
    }

    private func row(_ item: AnnotationStreamItem, in book: LibraryBookItem) -> some View {
        AnnotationListRow(
            item: item, theme: theme, metaLabel: AnnotationListRow.pageLabel(for: item.locator),
            menuLabel: String(localized: "Actions for an annotation in \(book.title)"),
            onOpen: { onNavigate(book, item.locator) },
            onEdit: { editingItem = item },
            onCopy: {
                switch item {
                case .highlight(let record): UIPasteboard.general.string = record.selectedText
                case .standalone(let record): UIPasteboard.general.string = record.content
                }
            },
            onDelete: { await delete(item, in: book) })
            .listRowBackground(DSColor.surface)
    }

    @MainActor private func delete(_ item: AnnotationStreamItem, in book: LibraryBookItem) async -> Bool {
        let persistence = PersistenceActor(modelContainer: modelContainer)
        // The list models also tell an open reader to take the mark off its page.
        switch item {
        case .highlight(let record):
            let model = HighlightListViewModel(
                bookFingerprintKey: book.fingerprintKey, store: persistence, totalTextLengthUTF16: nil)
            await model.loadHighlights()
            await model.removeHighlight(highlightId: record.highlightId)
            guard model.errorMessage == nil else { return false }
        case .standalone(let record):
            let model = AnnotationListViewModel(bookFingerprintKey: book.fingerprintKey, store: persistence)
            await model.removeAnnotation(annotationId: record.annotationId)
            guard model.errorMessage == nil else { return false }
        }
        refreshRevision += 1
        return true
    }

    @MainActor private func export(_ book: LibraryBookItem, format: ExportFormat) async {
        let result = await AnnotationExportFile.make(
            bookFingerprintKey: book.fingerprintKey, bookTitle: book.title,
            modelContainer: modelContainer, format: format)
        exportMessage = result.message
        exportFile = result.file
    }

    @MainActor private func loadRecords() async {
        isLoading = true
        errorMessage = nil
        let persistence = PersistenceActor(modelContainer: modelContainer)
        do {
            var loaded: [String: BookNotes] = [:]
            for book in books {
                try Task.checkCancellation()
                loaded[book.fingerprintKey] = BookNotes(
                    highlights: try await persistence.fetchHighlights(forBookWithKey: book.fingerprintKey),
                    notes: try await persistence.fetchAnnotations(forBookWithKey: book.fingerprintKey))
            }
            try Task.checkCancellation()
            records = loaded
            onCountChange(loaded.values.reduce(0) { $0 + $1.count })
            isLoading = false
        } catch is CancellationError {
        } catch {
            errorMessage = String(localized: "Your annotations could not be loaded. Please try again.")
            isLoading = false
        }
    }
}

private struct NotesLoadKey: Hashable {
    let bookKeys: [String]
    let revision: Int
}
