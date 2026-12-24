import SwiftUI

/// The frame of the contents panel, one for every format: contents or bookmarks, a filter, and a close button.
struct ReaderContentsShell<Content: View>: View {
    let theme: ReaderThemeV2
    let bookTitle: String
    @Binding var selectedTab: TOCSheetTab
    @Binding var query: String
    /// False while the page shown has no rows, so an empty page offers no filter.
    let canFilter: Bool
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationStack {
            content()
                .listStyle(.plain)
                .readerNativePanel(theme)
                .navigationTitle(bookTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { ReaderPanelCloseButton(action: onDismiss) }
                    ToolbarItem(placement: .principal) {
                        Picker("Contents", selection: $selectedTab) {
                            ForEach(TOCSheetTab.allCases) { tab in
                                Text(LocalizedStringKey(tab.rawValue)).tag(tab)
                                    .accessibilityIdentifier(tab == .contents
                                        ? "tocSheetContentsTab" : "tocSheetBookmarksTab")
                            }
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                }
                .readerRowFilter($query, isOffered: canFilter,
                                 prompt: selectedTab == .contents ? Text("Filter chapters") : Text("Filter bookmarks"))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .onChange(of: selectedTab) { _, _ in query = "" }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tocSheet")
    }
}

extension View {
    /// A filter field above a panel's rows, left out while there are none to filter.
    @ViewBuilder
    func readerRowFilter(_ query: Binding<String>, isOffered: Bool, prompt: Text) -> some View {
        if isOffered {
            searchable(text: query, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        } else {
            self
        }
    }
}

/// An empty contents or bookmarks page, or a filter that found nothing.
struct ReaderContentsEmptyState: View {
    let identifier: String
    let title: String
    let symbol: String
    let message: String
    var searchLabel: LocalizedStringKey?
    var onSearch: () -> Void = {}

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            if let searchLabel {
                Button(action: onSearch) { Label(searchLabel, systemImage: "magnifyingglass") }
                    .buttonStyle(.bordered)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

/// The bookmarks of a book, in the order of its pages, with the words found at each place.
struct ReaderBookmarkList: View {
    let theme: ReaderThemeV2
    let bookmarks: [BookmarkRecord]
    let query: String
    let didLoad: Bool
    var errorMessage: String?
    var onRetry: () -> Void = {}
    let chapterTitle: (Locator) -> String?
    /// The text at a place, for bookmarks, which keep only the place.
    var excerpt: ((Locator) async -> String?)?
    let onOpen: (BookmarkRecord) -> Void
    let onRemove: (UUID) -> Void
    let onRename: (UUID, String) -> Void

    @State private var excerpts: [UUID: String] = [:]
    @State private var renaming: BookmarkRecord?
    @State private var newTitle = ""

    private var shown: [BookmarkRecord] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return bookmarks }
        return bookmarks.filter { TOCTitleFilter.matches(title($0) + " " + (text($0) ?? ""), query: query) }
    }

    var body: some View {
        Group {
            if let errorMessage {
                ContentUnavailableView {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Retry", action: onRetry).accessibilityIdentifier("pdfBookmarksRetryButton")
                }
            } else if !didLoad {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if bookmarks.isEmpty {
                ReaderContentsEmptyState(
                    identifier: "bookmarkEmptyState", title: String(localized: "No bookmarks yet"), symbol: "bookmark",
                    message: String(localized: "Tap the bookmark icon in the top bar to save your place. Bookmarks let you jump back instantly."))
            } else if shown.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List(shown) { bookmark in row(bookmark).listRowBackground(Color.clear) }
            }
        }
        .task(id: bookmarks.map(\.bookmarkId)) {
            guard let excerpt else { return }
            for bookmark in bookmarks where excerpts[bookmark.bookmarkId] == nil {
                if let text = await excerpt(bookmark.locator) { excerpts[bookmark.bookmarkId] = text }
            }
        }
        .alert("Rename bookmark", isPresented: Binding(
            get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Save") {
                if let renaming { onRename(renaming.bookmarkId, newTitle) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func row(_ bookmark: BookmarkRecord) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button { onOpen(bookmark) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title(bookmark))
                        .font(.body.weight(.medium))
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .lineLimit(2)
                        .passageAlignment(title(bookmark))
                    if let text = text(bookmark) {
                        Text(text)
                            .font(.subheadline)
                            .foregroundStyle(ReadrPalette(theme: theme).muted)
                            .lineLimit(2)
                            .passageAlignment(text)
                    }
                    Text(details(bookmark))
                        .font(.footnote)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tocBookmarkRow-\(bookmark.bookmarkId)")
            Menu {
                Button { rename(bookmark) } label: { Label("Rename", systemImage: "pencil") }
                    .accessibilityIdentifier("pdfRenameBookmark-\(bookmark.bookmarkId)")
                Button(role: .destructive) { onRemove(bookmark.bookmarkId) } label: {
                    Label("Remove bookmark", systemImage: "trash")
                }
                .accessibilityIdentifier("pdfRemoveBookmark-\(bookmark.bookmarkId)")
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .frame(width: 44, height: 44, alignment: .topTrailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("More")
            .accessibilityIdentifier("bookmarkMore-\(bookmark.bookmarkId)")
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { onRemove(bookmark.bookmarkId) } label: {
                Label("Remove bookmark", systemImage: "trash")
            }
            Button { rename(bookmark) } label: { Label("Rename", systemImage: "pencil") }.tint(.gray)
        }
    }

    private func rename(_ bookmark: BookmarkRecord) {
        newTitle = bookmark.title ?? ""
        renaming = bookmark
    }

    private func ownTitle(_ bookmark: BookmarkRecord) -> String? {
        bookmark.title.flatMap { $0.isEmpty ? nil : $0 }
    }

    private func page(_ bookmark: BookmarkRecord) -> String? {
        bookmark.locator.page.map { String(localized: "Page \(String($0 + 1))") }
    }

    /// The reader's own name for it, else the chapter, else the page.
    private func title(_ bookmark: BookmarkRecord) -> String {
        namedTitle(bookmark) ?? words(bookmark) ?? String(localized: "Bookmark")
    }

    private func namedTitle(_ bookmark: BookmarkRecord) -> String? {
        ownTitle(bookmark) ?? chapterTitle(bookmark.locator) ?? page(bookmark)
    }

    /// The words in the book, under the title. A place with no name of any kind has them as its title.
    private func text(_ bookmark: BookmarkRecord) -> String? {
        namedTitle(bookmark) == nil ? nil : words(bookmark)
    }

    private func words(_ bookmark: BookmarkRecord) -> String? {
        if let quote = bookmark.locator.textQuote, !quote.isEmpty { return quote }
        return excerpts[bookmark.bookmarkId]
    }

    private func details(_ bookmark: BookmarkRecord) -> String {
        let shownTitle = title(bookmark)
        return [chapterTitle(bookmark.locator), page(bookmark)].compactMap { $0 }.filter { $0 != shownTitle }
            .joined(separator: " \u{00B7} ")
            .appendingWithDot(TOCSheet.bookmarkDateFormatter.string(from: bookmark.createdAt))
    }
}

private extension String {
    func appendingWithDot(_ other: String) -> String { isEmpty ? other : self + " \u{00B7} " + other }
}
