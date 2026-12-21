// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookDetail/
// OnlineBookView.swift, and Modules/Features/Reader/ReaderTOCViews.swift (ReaderTOCView as a
// detail page opens it). Left out: switching the book's source, reviews, related books, genres,
// author pages and variables, whose data the host does not have. A book read without being added
// leaves the library when its reader closes, unless it is saved there.

import SwiftUI

/// A book on a source's site: its details, its contents, reading it and adding it to the library.
struct OnlineBookView: View {
    let source: BookSourceSnapshot
    let bookURL: String
    /// What the search said of the book, shown until its own page answers.
    let result: BookSearchResult

    @StateObject private var actions = CatalogActionModel()
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor

    @State private var detail: BookDetail?
    @State private var chapters: [OnlineBookLedger.Chapter] = []
    @State private var isLoading = false
    @State private var hasLoaded = false
    @State private var errorMessage: String?
    /// Where the book was last read, which Continue returns to: the library's own record of it, or
    /// what the reader said while it was open, for a book that is not kept.
    @State private var lastPlace: Place?
    @State private var isInLibrary = false
    @State private var showsContents = false
    /// Chapters of a book in the library that reading needs the network for.
    @State private var uncached: Set<Int> = []
    /// Picked in the contents, opened once their sheet has gone.
    @State private var pendingChapter: Int?

    private struct Place: Equatable, Sendable {
        let url: String
        let offset: Int
    }

    private var book: OnlineBookIdentity? { OnlineBookIdentity(source: source, address: bookURL) }
    private var lastChapter: Int? { lastPlace.flatMap { place in chapters.firstIndex { $0.url == place.url } } }

    private func shown(_ detailed: String?, _ found: String?) -> String? {
        [detailed, found].lazy.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
    }

    private var title: String { shown(detail?.name, result.name) ?? String(localized: "Unknown Title") }
    private var author: String { shown(detail?.author, result.author) ?? "" }
    private var coverURL: URL? { shown(detail?.coverUrl, result.coverUrl).flatMap { source.address($0) } }
    private var canRead: Bool { !chapters.isEmpty && book != nil && actions.action == nil }

    var body: some View {
        BookDetailScaffold(title: title, compactAction: readAction, onRefresh: { await load() }) {
            BookDetailHero(
                cover: RemoteBookCover(url: coverURL, title: title, author: author),
                title: title, author: author, meta: "", primary: readAction, secondary: libraryAction,
                source: BookDetailHeroSource(name: source.sourceName, facts: facts)
            )
        } content: {
            VStack(spacing: DSSpacing.xl) {
                BookDetailActionStatus(actions: actions)
                if let intro = shown(detail?.intro, nil) {
                    BookDetailIntroSection(text: intro)
                }
                BookDetailChapterSection(
                    titles: chapters.map(\.name), isLoading: isLoading || !hasLoaded, errorMessage: errorMessage,
                    resumeIndex: lastChapter, canOpen: canRead,
                    onRetry: { Task { await load() } }, onShowAll: { showsContents = true }, onOpen: open
                )
                BookDetailInfoSection(items: infoItems)
            }
        } actions: {
            if let page = source.address(bookURL) {
                ShareLink(item: page)
            }
        }
        .task {
            // Coming back from a chapter keeps what is loaded.
            guard !hasLoaded else { return }
            await load()
        }
        .sheet(isPresented: $showsContents, onDismiss: {
            guard let index = pendingChapter else { return }
            pendingChapter = nil
            open(index)
        }) {
            OnlineBookContentsView(titles: chapters.map(\.name), current: lastChapter, uncached: uncached) {
                pendingChapter = $0
            }
            .task { await readStoredChapters() }
        }
        .task(id: actions.action) { if actions.action == nil { await readLibrary() } }
        .onChange(of: actions.savedItemIDs) { Task { await readLibrary() } }
        .onReceive(NotificationCenter.default.publisher(for: .readerPositionDidChange)) { note in
            guard let locator = note.object as? Locator, locator.bookFingerprint == book?.fingerprint,
                  let read = OnlineChapterReference.parse(locator.href) else { return }
            lastPlace = Place(url: read.url, offset: read.offset)
        }
        .onDisappear { actions.cancelForDisappearance() }
        .catalogReader(actions)
    }

    private var facts: [String] {
        chapters.isEmpty ? [sourcesText("Online")] : [sourcesText("Online"), sourcesText("\(chapters.count) chapters")]
    }

    private var infoItems: [BookDetailInfoItem] {
        chapters.isEmpty ? [] : [BookDetailInfoItem(id: "chapters", label: sourcesText("Chapters"),
                                                    value: chapters.count.formatted())]
    }

    private var readAction: BookDetailAction {
        BookDetailAction(title: lastChapter == nil ? sourcesText("Start reading") : sourcesText("Continue reading"),
                         systemImage: "book.fill", isBusy: actions.action == .read, isEnabled: canRead,
                         identifier: "onlineBookRead", action: { begin(.read, at: isInLibrary ? nil : lastPlace) })
    }

    private var libraryAction: BookDetailAction {
        BookDetailAction(title: isInLibrary ? sourcesText("In the library") : sourcesText("Add to library"),
                         systemImage: isInLibrary ? "checkmark" : "plus", isBusy: actions.action == .addToLibrary,
                         isEnabled: canRead && !isInLibrary, identifier: "onlineBookSave",
                         action: { begin(.addToLibrary, at: lastPlace) })
    }

    /// Only a book the library keeps has chapters stored; without that every chapter is fetched.
    private func readStoredChapters() async {
        guard isInLibrary, let book else { uncached = []; return }
        let urls = chapters.map(\.url)
        let stored = await OnlineBookStore.shared.storedURLs(of: book, among: urls)
        uncached = Set(urls.indices.filter { !stored.contains(urls[$0]) })
    }

    /// Whether the library has the book, and where it was left there.
    private func readLibrary() async {
        guard let persistenceActor, let key = book?.fingerprint.canonicalKey else { return }
        let record = try? await persistenceActor.findBook(byFingerprintKey: key)
        isInLibrary = record != nil && !CatalogTransientStore.isMarked(key)
        guard isInLibrary, let locator = try? await persistenceActor.loadPosition(bookFingerprintKey: key),
              let read = OnlineChapterReference.parse(locator.href) else { return }
        lastPlace = Place(url: read.url, offset: read.offset)
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let pipeline = BookSourcePipeline.live()
        do {
            var contentsURL = bookURL
            do {
                let info = try await pipeline.bookInfo(source: source, bookUrl: bookURL)
                detail = info
                if let address = info.tocUrl, !address.isEmpty { contentsURL = address }
            } catch PipelineError.missingBookInfoRule {
                // The source describes no detail page: the book's own page is its contents.
            }
            let found = try await pipeline.chapters(source: source, tocUrl: contentsURL)
            // The list as the book will have it: each address once, headings without one left out.
            var contents = OnlineBookLedger()
            contents.merge(found.compactMap { chapter in
                source.address(chapter.url).map { ($0.absoluteString, chapter.name) }
            })
            chapters = contents.chapters
            hasLoaded = true
        } catch {
            guard !Task.isCancelled else { return }
            hasLoaded = true
            // A list already on screen is worth more than the error of refreshing it.
            if chapters.isEmpty { errorMessage = BookSourceErrorText.text(for: error) }
        }
    }

    private func open(_ index: Int) {
        guard chapters.indices.contains(index) else { return }
        begin(.read, at: Place(url: chapters[index].url, offset: 0))
    }

    /// Brings the book into the library, for good or while it is read, opening at `place`; nil
    /// keeps the place the library has.
    private func begin(_ action: CatalogActionModel.Action, at place: Place?) {
        guard canRead, let book else { return }
        let listed = chapters.map { ChapterInfo(name: $0.name, url: $0.url) }
        let (source, title, author) = (source, title, author)
        actions.begin(action, itemID: book.book, title: title, importer: bookImporter, persistence: persistenceActor,
                      prepare: { record, persistence in
            try await OnlineBookStore.shared.restorePlaces(of: book, from: persistence.modelContainer)
            let ledger = try await OnlineBookStore.shared.record(listed, of: book, source: source)
            if record.author?.isEmpty != false, !author.isEmpty {
                try await persistence.updateBookTitle(
                    fingerprintKey: record.fingerprintKey, title: record.title, author: author)
            }
            if let place, let locator = ledger.locator(url: place.url, offset: place.offset, of: book) {
                try await persistence.savePosition(
                    bookFingerprintKey: record.fingerprintKey, locator: locator, deviceId: ReaderContainerView.deviceId)
            }
        }, download: { try book.writeDocument() })
    }
}

/// The whole contents: searchable, in either order, opening on the chapter last read.
private struct OnlineBookContentsView: View {
    let titles: [String]
    let current: Int?
    /// Chapters not stored yet, marked as upstream marks them.
    var uncached: Set<Int> = []
    let onSelect: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var isReversed = false

    private struct Entry: Identifiable {
        let id: Int
        let title: String
    }

    private var entries: [Entry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = titles.enumerated().compactMap { index, title in
            query.isEmpty || title.localizedStandardContains(query) ? Entry(id: index, title: title) : nil
        }
        return isReversed ? matching.reversed() : matching
    }

    var body: some View {
        let shown = entries
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section {
                        ForEach(shown) { row($0) }
                    } header: {
                        if searchText.isEmpty { Text(sourcesText("\(titles.count) chapters")) }
                    }
                }
                .listStyle(.plain)
                .overlay { if shown.isEmpty { ContentUnavailableView.search(text: searchText) } }
                .onAppear { if let current { proxy.scrollTo(current, anchor: .center) } }
                .onChange(of: isReversed) { if let current { proxy.scrollTo(current, anchor: .center) } }
            }
            .sourcesPageSurface()
            .navigationTitle(sourcesText("Contents"))
            .toolbarTitleDisplayMode(.inline)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: sourcesText("Search chapters"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Label(sourcesText("Close"), systemImage: "xmark").labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(sourcesText("Order"), selection: $isReversed) {
                            Text(sourcesText("First to last")).tag(false)
                            Text(sourcesText("Last to first")).tag(true)
                        }
                    } label: {
                        Label(sourcesText("Order"), systemImage: "arrow.up.arrow.down").labelStyle(.iconOnly)
                    }
                }
            }
        }
    }

    private func row(_ entry: Entry) -> some View {
        Button {
            onSelect(entry.id)
            dismiss()
        } label: {
            HStack(spacing: DSSpacing.md) {
                Text(entry.title)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: DSSpacing.sm)
                if uncached.contains(entry.id) {
                    // Upstream ReaderTOCViews.swift TOCUncachedMark: reading it needs the network.
                    Image(systemName: "icloud")
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .accessibilityHidden(true)
                }
                Image(systemName: "chevron.forward")
                    .font(DSFont.caption.weight(.semibold))
                    .foregroundStyle(DSColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(entry.id == current ? .isSelected : [])
        .accessibilityValue(uncached.contains(entry.id) ? sourcesText("Not downloaded") : "")
        .listRowBackground(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(entry.id == current ? DSColor.textPrimary.opacity(0.07) : Color.clear)
                .padding(.horizontal, DSSpacing.sm)
        )
        .id(entry.id)
    }
}
