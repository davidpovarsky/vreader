// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookDetail/
// OnlineBookView.swift, and Modules/Features/Reader/ReaderTOCViews.swift (ReaderTOCView as a
// detail page opens it). Left out: adding the online book to the shelf and switching its source,
// as the host's library holds files; and reviews, related books, genres, author pages and
// variables, whose data it does not have. A chapter is saved from its open reader instead.

import SwiftUI

/// A book on a source's site: its details, its contents, and reading a chapter in the app's reader.
struct OnlineBookView: View {
    let source: BookSourceSnapshot
    let bookURL: String
    /// What the search said of the book, shown until its own page answers.
    let result: BookSearchResult

    @StateObject private var actions = CatalogActionModel()
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor

    @State private var detail: BookDetail?
    @State private var chapters: [ChapterInfo] = []
    @State private var isLoading = false
    @State private var hasLoaded = false
    @State private var errorMessage: String?
    /// The chapter last opened from this page, which Continue opens again.
    @State private var lastChapter: Int?
    @State private var showsContents = false
    /// Picked in the contents, opened once their sheet has gone.
    @State private var pendingChapter: Int?

    private func shown(_ detailed: String?, _ found: String?) -> String? {
        [detailed, found].lazy.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
    }

    private var title: String { shown(detail?.name, result.name) ?? String(localized: "Unknown Title") }
    private var author: String { shown(detail?.author, result.author) ?? "" }
    private var coverURL: URL? { shown(detail?.coverUrl, result.coverUrl).flatMap { source.address($0) } }
    private var canRead: Bool { !chapters.isEmpty && actions.action == nil }

    var body: some View {
        BookDetailScaffold(title: title, compactAction: readAction, onRefresh: { await load() }) {
            BookDetailHero(
                cover: RemoteBookCover(url: coverURL, title: title, author: author),
                title: title, author: author, meta: "", primary: readAction, secondary: nil,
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
            OnlineBookContentsView(titles: chapters.map(\.name), current: lastChapter) { pendingChapter = $0 }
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
                         identifier: "onlineBookRead", action: { open(lastChapter ?? 0) })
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
            chapters = found
            if let last = lastChapter, !found.indices.contains(last) { lastChapter = nil }
            hasLoaded = true
        } catch {
            guard !Task.isCancelled else { return }
            hasLoaded = true
            // A list already on screen is worth more than the error of refreshing it.
            if chapters.isEmpty { errorMessage = BookSourceErrorText.text(for: error) }
        }
    }

    private func open(_ index: Int) {
        guard canRead, chapters.indices.contains(index) else { return }
        let chapter = chapters[index]
        let source = source
        lastChapter = index
        actions.begin(.read, itemID: "\(index)-\(chapter.url)", title: title + " · " + chapter.name,
                      importer: bookImporter, persistence: persistenceActor) {
            try await BookSourceChapterFile.download(chapter, from: source)
        }
    }
}

/// The whole contents: searchable, in either order, opening on the chapter last read.
private struct OnlineBookContentsView: View {
    let titles: [String]
    let current: Int?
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
                Image(systemName: "chevron.forward")
                    .font(DSFont.caption.weight(.semibold))
                    .foregroundStyle(DSColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(entry.id == current ? .isSelected : [])
        .listRowBackground(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(entry.id == current ? DSColor.textPrimary.opacity(0.07) : Color.clear)
                .padding(.horizontal, DSSpacing.sm)
        )
        .id(entry.id)
    }
}
