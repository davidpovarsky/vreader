// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Search/SearchRecents.swift, SearchRecentsPanel.swift, SearchBookListRow.swift,
// SearchProgressControl.swift, UnifiedSearchGroups.swift (the chips) and
// SearchSourceScopeSheet.swift.
// Host changes: the books are the host's records; books read without being shelved are not
// kept by the host, so none are listed; the scope is over the host's places.
import SwiftUI

// MARK: - Recent searches

/// The searches the page offers again, newest first. Kept on this device in user defaults.
struct RecentSearchQueries: Equatable, RawRepresentable {
    static let storageKey = "library.search.recentQueries"
    /// How many it keeps, and lists.
    static let limit = 5

    private(set) var queries: [String]

    init(queries: [String] = []) {
        self.queries = Array(queries.prefix(Self.limit))
    }

    /// The list with `query` at the front. Searching for something again lifts it rather
    /// than listing it twice; the match ignores case and full- or half-width forms.
    func recording(_ query: String) -> RecentSearchQueries {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return self }
        let others = queries.filter {
            $0.compare(trimmed, options: [.caseInsensitive, .widthInsensitive]) != .orderedSame
        }
        return RecentSearchQueries(queries: [trimmed] + others)
    }

    init?(rawValue: String) {
        guard let queries = try? JSONDecoder().decode([String].self, from: Data(rawValue.utf8)) else { return nil }
        self.init(queries: queries)
    }

    var rawValue: String {
        (try? JSONEncoder().encode(queries)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }
}

/// What the page lists as read recently. Clearing only moves where the list starts: the
/// books and their history are untouched, and a book opened afterwards comes back.
enum RecentReadingSelection {
    static let clearedAtStorageKey = "library.search.recentReadingClearedAt"
    /// Apple Books lists three under Recently Viewed.
    static let limit = 3

    static func books(_ books: [LibraryBookItem], clearedAt: Double) -> [LibraryBookItem] {
        let start = clearedAt > 0 ? Date(timeIntervalSinceReferenceDate: clearedAt) : .distantPast
        return books
            .compactMap { book in (book.lastReadAt ?? book.lastOpenedAt).map { (book: book, date: $0) } }
            .filter { $0.date > start }
            .sorted { $0.date > $1.date }
            .prefix(limit)
            .map(\.book)
    }
}

// MARK: - Idle content

/// What the page shows while its field is empty: recent searches and recent reading, and
/// with neither to list, the page's own hint.
struct SearchIdleContent<Hint: View>: View {
    let books: [LibraryBookItem]
    let coverVersion: Int
    let onSearch: (String) -> Void
    let onOpenBook: (LibraryBookItem) -> Void
    @ViewBuilder let hint: () -> Hint

    @AppStorage(RecentSearchQueries.storageKey) private var recentQueries = RecentSearchQueries()
    @AppStorage(RecentReadingSelection.clearedAtStorageKey) private var readingClearedAt: Double = 0

    var body: some View {
        let recent = RecentReadingSelection.books(books, clearedAt: readingClearedAt)
        if recentQueries.queries.isEmpty, recent.isEmpty {
            hint()
        } else {
            SearchRecentsList(
                queries: recentQueries.queries,
                books: recent,
                coverVersion: coverVersion,
                onSearch: onSearch,
                onClearQueries: { recentQueries = RecentSearchQueries() },
                onOpenBook: onOpenBook,
                onClearBooks: { readingClearedAt = Date().timeIntervalSinceReferenceDate }
            )
        }
    }
}

/// Laid out as Apple Books' search lays out Recently Searched and Recently Viewed: each under
/// a bold serif title with Clear beside it and a rule under both.
private struct SearchRecentsList: View {
    let queries: [String]
    let books: [LibraryBookItem]
    let coverVersion: Int
    let onSearch: (String) -> Void
    let onClearQueries: () -> Void
    let onOpenBook: (LibraryBookItem) -> Void
    let onClearBooks: () -> Void

    var body: some View {
        // Plain rows, no `Section`: a list section adds a gap above itself and a rule of its
        // own over the first row, which Apple Books' lists do not have.
        List {
            if !queries.isEmpty {
                SearchRecentsHeader(
                    title: shelfLocalized("Recent Searches"),
                    clearAccessibilityLabel: shelfLocalized("Clear recent searches"),
                    onClear: onClearQueries
                )
                // The first row measures the list's scroll for the tab's title.
                .background { Color.clear.rootTabTitleScrollAnchor() }
                .searchListRow()
                .listRowSeparator(.hidden, edges: .top)

                ForEach(queries, id: \.self) { query in
                    Button {
                        searchAgain(query)
                    } label: {
                        RecentQueryLabel(query: query)
                    }
                    .accessibilityHint(String(localized: "Search"))
                    .accessibilityIdentifier("search.recentQuery")
                    .searchListRow()
                    .listRowSeparator(query == queries.last ? .hidden : .visible, edges: .bottom)
                }
            }

            if !books.isEmpty {
                SearchRecentsHeader(
                    title: shelfLocalized("Recently Read"),
                    clearAccessibilityLabel: shelfLocalized("Clear recently read"),
                    onClear: onClearBooks
                )
                .background { if queries.isEmpty { Color.clear.rootTabTitleScrollAnchor() } }
                .searchListRow()
                .listRowSeparator(.hidden, edges: .top)

                ForEach(books) { book in
                    Button {
                        onOpenBook(book)
                    } label: {
                        SearchBookListRow(content: SearchBookListRowContent(book: book)) {
                            BookshelfCoverArtwork(book: book, coverVersion: coverVersion)
                        }
                    }
                    .accessibilityIdentifier("search.recentBook")
                    .searchListRow()
                    .listRowSeparator(book.id == books.last?.id ? .hidden : .visible, edges: .bottom)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .scrollEdgeEffectStyle(.soft, for: .all)
    }

    /// Runs a search as the keyboard's own search key does: the field keeps the words
    /// and stays active, the keyboard goes.
    private func searchAgain(_ text: String) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        onSearch(text)
    }
}

private struct SearchRecentsHeader: View {
    let title: String
    /// Clear alone does not say which list it empties.
    let clearAccessibilityLabel: String
    let onClear: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.md) {
            Text(title)
                .font(ShelfFont.serifSectionTitle)
                .foregroundStyle(DSColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            // Borderless, so only the word answers a tap and not the whole row.
            Button(shelfLocalized("Clear"), action: onClear)
                .buttonStyle(.borderless)
                .font(DSFont.body)
                .foregroundStyle(DSColor.textPrimary)
                .contentShape(Rectangle().inset(by: -DSSpacing.sm))
                .accessibilityLabel(clearAccessibilityLabel)
        }
        .padding(.top, DSSpacing.xl)
        .padding(.bottom, DSSpacing.sm)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
    }
}

/// A past search: a magnifying glass, then the words.
private struct RecentQueryLabel: View {
    let query: String

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .accessibilityHidden(true)
            Text(query)
                .font(DSFont.body)
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.leading, DSSpacing.sm)
        .padding(.vertical, DSSpacing.md)
        .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
        .contentShape(Rectangle())
    }
}

extension View {
    /// A row of the search page's lists: their inset, and the page behind it.
    func searchListRow() -> some View {
        listRowInsets(EdgeInsets(
            top: 0,
            leading: ShelfLayout.searchListHorizontalInset,
            bottom: 0,
            trailing: ShelfLayout.searchListHorizontalInset
        ))
        .listRowBackground(Color.clear)
    }
}

// MARK: - Row

/// What a book row on the search page says: its title, the author, and one line of detail.
struct SearchBookListRowContent: Equatable {
    let title: String
    let author: String
    let detail: String
    /// A passage takes more room than a line of detail.
    var detailLines = 1

    var accessibilityLabel: String {
        [title, author, detail].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

extension SearchBookListRowContent {
    /// A book in the library, its detail its format and how far it has been read.
    init(book: LibraryBookItem) {
        let progress: String = switch book.readingProgressState {
        case .notStarted: String(localized: "Not started")
        case .finished: String(localized: "Finished")
        case .inProgress(let fraction): shelfLocalized("\(Int(fraction * 100))% read")
        }
        self.init(title: book.title, author: book.author ?? "", detail: book.formatBadge + " · " + progress)
    }
}

/// One book, as Apple Books lists one in its search: a small shadowed cover, and beside it,
/// centred on the cover, the title, the author, and a line of detail in grey.
struct SearchBookListRow<Cover: View>: View {
    let content: SearchBookListRowContent
    @ViewBuilder let cover: () -> Cover

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .center, spacing: ShelfLayout.searchListCoverTextSpacing) {
            cover()
                .frame(width: ShelfLayout.searchListCoverWidth, height: ShelfLayout.searchListCoverHeight)
                .clipShape(RoundedRectangle(cornerRadius: DSRadius.searchListCover, style: .continuous))
                .shadow(
                    color: DSColor.searchListCoverShadow,
                    radius: DSLayout.searchListCoverShadowRadius,
                    y: DSLayout.searchListCoverShadowY
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(content.title)
                    .font(DSFont.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                if !content.author.isEmpty {
                    Text(content.author)
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                }
                Text(content.detail)
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(content.detailLines + (dynamicTypeSize.isAccessibilitySize ? 1 : 0))
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, DSSpacing.sm)
        .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }
}

// MARK: - Chips

/// A chip's face: its title, then a chevron.
struct SearchFilterChipLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            Text(title)
            Image(systemName: "chevron.down")
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        .font(DSFont.caption)
    }
}

extension View {
    /// The search's filter chips: a small capsule, tinted while it narrows the search.
    func searchFilterChip(isActive: Bool) -> some View {
        buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(isActive ? DSColor.accent : DSColor.textSecondary)
    }
}

/// The kind chip: all, or one group of results.
struct SearchKindFilterChip: View {
    @Bindable var session: LibrarySearchSession

    var body: some View {
        Menu {
            Picker(shelfLocalized("Kind"), selection: $session.kindFilter) {
                Text(shelfLocalized("All")).tag(LibrarySearchKind?.none)
                ForEach(LibrarySearchKind.allCases, id: \.self) { kind in
                    Text(kind.title).tag(LibrarySearchKind?.some(kind))
                }
            }
        } label: {
            SearchFilterChipLabel(title: session.kindFilter?.title ?? shelfLocalized("Kind"))
        }
        .searchFilterChip(isActive: session.kindFilter != nil)
        .accessibilityLabel(shelfLocalized("Kind"))
        .accessibilityValue(session.kindFilter?.title ?? shelfLocalized("All"))
        .accessibilityIdentifier("search.kindFilter")
        .frame(minHeight: DSLayout.minimumTapTarget)
    }
}

// MARK: - Progress

/// A search's progress and its pause control in one, as the App Store draws a download: a
/// ring that fills as the places answer. Beside it, how many have, and any that failed.
struct SearchProgressControl: View {
    let session: LibrarySearchSession

    private var count: String { "\(session.completed)/\(session.total)" }

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.xs) {
                Text(count)
                if session.timedOutCount > 0 {
                    Text(shelfLocalized("\(session.timedOutCount) timed out"))
                        .foregroundStyle(.orange) // upstream DSColor.warning; the host has none
                }
                if session.failedCount > 0 {
                    Text(shelfLocalized("\(session.failedCount) failed"))
                        .foregroundStyle(DSColor.destructive)
                }
            }
            .font(DSFont.footnote)
            .monospacedDigit()
            .foregroundStyle(DSColor.textSecondary)
            .lineLimit(1)
            Button {
                if session.isPaused { session.resume() } else { session.pause() }
            } label: {
                SearchProgressRing(
                    fraction: Double(session.completed) / Double(max(session.total, 1)), isPaused: session.isPaused)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(
                session.isPaused ? shelfLocalized("Continue searching") : shelfLocalized("Pause searching"))
            .accessibilityValue(count)
            .accessibilityIdentifier("search.progress")
            // Host: upstream stops a search only with a new one; here it can also be stopped.
            .contextMenu {
                Button(role: .destructive) { session.stop() } label: {
                    Label(shelfLocalized("Stop searching"), systemImage: "stop.fill")
                }
            }
            .accessibilityAction(named: shelfLocalized("Stop searching")) { session.stop() }
        }
    }
}

private struct SearchProgressRing: View {
    let fraction: Double
    let isPaused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(DSColor.neutralControlFill, lineWidth: ShelfLayout.searchProgressRingLineWidth)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(
                    DSColor.accent,
                    style: StrokeStyle(lineWidth: ShelfLayout.searchProgressRingLineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Image(systemName: isPaused ? "play.fill" : "pause.fill")
                .font(DSFont.fixed(size: ShelfLayout.searchProgressRingGlyphSize, weight: .bold))
                .foregroundStyle(DSColor.accent)
                .accessibilityHidden(true)
        }
        .frame(width: ShelfLayout.searchProgressRingSize, height: ShelfLayout.searchProgressRingSize)
        // The arc follows each answer smoothly; with Reduce Motion it steps.
        .animation(reduceMotion ? nil : DSAnimation.standard, value: fraction)
        .frame(minWidth: DSLayout.minimumTapTarget, minHeight: DSLayout.minimumTapTarget)
        .contentShape(Rectangle())
    }
}

// MARK: - Scope sheet

struct SearchSourceScopeSheet: View {
    struct Source: Identifiable {
        let id: String
        let name: String
        let detail: String
    }

    let sources: [Source]
    let onSave: (LibrarySearchScope) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isCustom: Bool
    @State private var selected: Set<String>
    @State private var sourceQuery = ""

    init(sources: [Source], initialScope: LibrarySearchScope, onSave: @escaping (LibrarySearchScope) -> Void) {
        self.sources = sources
        self.onSave = onSave
        _isCustom = State(initialValue: initialScope.chosen != nil)
        _selected = State(initialValue: initialScope.chosen ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                Section(shelfLocalized("Search in")) {
                    Picker(shelfLocalized("Search in"), selection: $isCustom) {
                        Text(shelfLocalized("All sources")).tag(false)
                        Text(shelfLocalized("Chosen sources")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(DSColor.surface)
                }

                if isCustom {
                    Section(shelfLocalized("Quick selection")) {
                        Button(shelfLocalized("Select All")) { selected = Set(sources.map(\.id)) }
                        Button(shelfLocalized("Clear")) { selected.removeAll() }
                    }
                    .listRowBackground(DSColor.surface)
                    sourceSection
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(DSColor.groupedBackground.ignoresSafeArea())
            .navigationTitle(shelfLocalized("Search in"))
            .toolbarTitleDisplayMode(.inline)
            .searchable(text: $sourceQuery, prompt: shelfLocalized("Search sources"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").accessibilityHidden(true)
                    }
                    .accessibilityLabel(String(localized: "Cancel"))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSave(isCustom ? LibrarySearchScope(chosen: validSelection) : .all)
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark").accessibilityHidden(true)
                    }
                    .disabled(!canSave)
                    .accessibilityLabel(String(localized: "Done"))
                    .accessibilityIdentifier("search.scopeDone")
                }
            }
        }
    }

    @ViewBuilder
    private var sourceSection: some View {
        Section {
            if filteredSources.isEmpty {
                ContentUnavailableView.search(text: sourceQuery)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(filteredSources) { sourceRow($0) }
            }
        } footer: {
            if !canSave {
                Text(shelfLocalized("Choose at least one source."))
                    .foregroundStyle(DSColor.destructive)
            }
        }
    }

    private func sourceRow(_ source: Source) -> some View {
        let isSelected = selected.contains(source.id)
        return Button {
            if isSelected { selected.remove(source.id) } else { selected.insert(source.id) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.md) {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(source.name)
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                    Text(source.detail)
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: DSSpacing.sm)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(DSColor.surface)
        .accessibilityLabel(source.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var filteredSources: [Source] {
        let query = sourceQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return sources }
        return sources.filter {
            $0.name.localizedCaseInsensitiveContains(query) || $0.detail.localizedCaseInsensitiveContains(query)
        }
    }

    private var validSelection: Set<String> { selected.intersection(sources.map(\.id)) }
    private var canSave: Bool { !isCustom || !validSelection.isEmpty }
}
