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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var counts: [String: Int] = [:]
    @State private var refreshRevision = 0
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var editingItem: AnnotationStreamItem?
    @State private var detailRevision = 0

    private var annotatedBooks: [LibraryBookItem] {
        books.filter { (counts[$0.fingerprintKey] ?? 0) > 0 }
    }
    private var selectedBook: LibraryBookItem? {
        annotatedBooks.first { $0.fingerprintKey == selectedBookKey } ?? annotatedBooks.first
    }
    private var loadKey: NotesLoadKey {
        NotesLoadKey(bookKeys: books.map(\.fingerprintKey), revision: refreshRevision)
    }

    var body: some View {
        Group {
            if isLoading && counts.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn’t load annotations", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Retry") { refreshRevision += 1 }
                }
            } else if annotatedBooks.isEmpty {
                ContentUnavailableView {
                    Label("Nothing highlighted yet", systemImage: "highlighter")
                }
            } else {
                GeometryReader { geometry in
                    if geometry.size.width >= 700 && !dynamicTypeSize.isAccessibilitySize {
                        HStack(spacing: 0) {
                            ScrollView {
                                LazyVStack(spacing: 2) {
                                    ForEach(annotatedBooks) { book in pickerRow(book) }
                                }
                                .padding(8)
                            }
                            .frame(width: 250)
                            DSColor.separator.frame(width: 1)
                            annotationDetail
                        }
                    } else {
                        VStack(spacing: 0) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(annotatedBooks) { book in pickerRow(book).frame(width: 200) }
                                }
                                .padding(.horizontal, DSSpacing.lg).padding(.vertical, DSSpacing.sm)
                            }
                            DSColor.separator.frame(height: 1)
                            annotationDetail
                        }
                    }
                }
            }
        }
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .task(id: loadKey) { await loadCounts() }
        .sheet(item: $editingItem, onDismiss: {
            detailRevision += 1
            refreshRevision += 1
        }) { item in
            ReadrLibraryAnnotationEditor(
                item: item, modelContainer: modelContainer,
                theme: colorScheme == .dark ? .dark : .paper
            )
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

    private func pickerRow(_ book: LibraryBookItem) -> some View {
        Button { selectedBookKey = book.fingerprintKey } label: {
            HStack(alignment: .top, spacing: DSSpacing.md) {
                BookCoverArtView(
                    image: CustomCoverStore.loadCover(for: book.fingerprintKey),
                    fingerprintKey: book.fingerprintKey, title: book.title, author: book.author,
                    previewSource: book.isReadable ? .local(format: book.format) : nil
                )
                .frame(width: LibraryCardTokens.rowCoverWidth, height: LibraryCardTokens.rowCoverHeight)
                VStack(alignment: .leading, spacing: 3) {
                    Text(book.title)
                        .font(DSFont.bookshelfRowTitle)
                        .foregroundStyle(DSColor.textPrimary).lineLimit(2)
                    Text("\(counts[book.fingerprintKey] ?? 0) annotations")
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selectedBook?.id == book.id ? DSColor.surface : .clear,
                        in: RoundedRectangle(cornerRadius: DSRadius.md))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedBook?.id == book.id ? .isSelected : [])
        .accessibilityIdentifier("readrNotesBook_\(book.fingerprintKey)")
    }

    @ViewBuilder private var annotationDetail: some View {
        if let book = selectedBook {
            HighlightsSheet(
                bookFingerprintKey: book.fingerprintKey,
                modelContainer: modelContainer,
                theme: colorScheme == .dark ? .dark : .paper,
                onNavigate: { onNavigate(book, $0) },
                onDismiss: { },
                onEdit: { editingItem = $0 },
                showsCloseButton: false,
                readerBookTitle: book.title
            )
            .id("\(book.fingerprintKey):\(detailRevision)")
        }
    }

    @MainActor private func loadCounts() async {
        isLoading = true
        errorMessage = nil
        let persistence = PersistenceActor(modelContainer: modelContainer)
        do {
            var loaded: [String: Int] = [:]
            for book in books {
                try Task.checkCancellation()
                let highlights = try await persistence.fetchHighlights(forBookWithKey: book.fingerprintKey)
                let notes = try await persistence.fetchAnnotations(forBookWithKey: book.fingerprintKey)
                loaded[book.fingerprintKey] = highlights.count + notes.count
            }
            try Task.checkCancellation()
            counts = loaded
            onCountChange(loaded.values.reduce(0, +))
            isLoading = false
        } catch is CancellationError {
            // A new library snapshot or edit starts the next cancellable load.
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
