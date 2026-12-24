// Purpose: Feature #62 WI-4 — `HighlightsSheet`'s count/stream helpers,
// card meta-label formatting, empty-state copy, and DEBUG testing hooks.
//
// Split out of `HighlightsSheet.swift` to keep the main view file under
// the ~300-line guideline (`.claude/rules/50-codebase-conventions.md`
// §9) — the `+Sheets.swift` split pattern `ReaderContainerView` uses.
//
// @coordinates-with: HighlightsSheet.swift, AnnotationStreamBuilder.swift,
//   AnnotationStreamItem.swift, Locator.swift

import SwiftUI

extension HighlightsSheet {

    // MARK: - Records

    /// The loaded highlight records (empty before the `.task` resolves).
    var highlights: [HighlightRecord] { highlightVM?.highlights ?? [] }

    /// The loaded standalone-annotation records.
    var annotations: [AnnotationRecord] { annotationVM?.annotations ?? [] }

    // MARK: - Counts + stream

    /// The four filter-chip counts, computed by the pure
    /// `AnnotationStreamBuilder` per the #860 design semantics.
    var filterCounts: [HighlightsSheetFilter: Int] {
        AnnotationStreamBuilder.counts(highlights: highlights, annotations: annotations)
    }

    /// The card stream for the active filter — newest-first, interleaved.
    var currentStream: [AnnotationStreamItem] {
        AnnotationStreamBuilder.stream(
            highlights: highlights, annotations: annotations, filter: activeFilter
        )
    }

    // MARK: - Card meta label

    /// The `chapter · p. N` meta sub-line a card shows, per the
    /// `HighlightsSheetV3` design. The chapter is resolved from
    /// `tocEntries` (the last entry at or before the locator — the same
    /// matching rule `TOCSheet` uses); the page is the 1-based display
    /// number. Each component degrades gracefully: a book with no TOC
    /// yields no chapter; an EPUB/TXT locator yields no page.
    func metaLabel(for locator: Locator) -> String {
        var parts: [String] = []
        if let chapter = chapterTitle(for: locator) { parts.append(chapter) }
        if let page = locator.page { parts.append(String(localized: "p. \(page + 1)")) }
        return parts.joined(separator: " · ")
    }

    /// The TOC chapter title containing `locator` — the title of the
    /// last `tocEntries` entry at or before that position, matched by
    /// `charOffsetUTF16` (TXT/MD), `page` (PDF), or `href` (EPUB).
    /// `nil` when the book ships no TOC or no entry precedes the locator.
    func chapterTitle(for locator: Locator) -> String? {
        ReaderChapterLookup.title(of: locator, in: tocEntries)
    }

    // MARK: - Empty-state copy (per filter, per #860 design)

    /// Empty-state heading for a filter — pinned to `HighlightsSheetV3`.
    func emptyTitle(_ filter: HighlightsSheetFilter) -> String {
        switch filter {
        case .all:        return String(localized: "No highlights or notes yet")
        case .highlights: return String(localized: "No highlights yet")
        case .notes:      return String(localized: "No notes yet")
        case .bookmarks:  return String(localized: "No bookmarks yet")
        }
    }

    /// Empty-state body for a filter — pinned to `HighlightsSheetV3`.
    func emptyBody(_ filter: HighlightsSheetFilter) -> String {
        switch filter {
        case .all:
            return String(localized: "Long-press any passage to highlight or add a note. Or tap the note icon on a chapter to leave a standalone note that isn't tied to a passage.")
        case .highlights:
            return String(localized: "Long-press any passage to highlight it. Pick a colour to keep them organised.")
        case .notes:
            return String(localized: "Add a note to any highlight, or leave a standalone note at a chapter.")
        case .bookmarks:
            return String(localized: "Tap the bookmark icon in the top bar to save your place.")
        }
    }

    /// The empty-state view's accessibility identifier — distinct for
    /// the Bookmarks filter so XCUITest can target it.
    var emptyStateIdentifier: String {
        activeFilter == .bookmarks ? "highlightsBookmarksEmptyState" : "highlightsEmptyState"
    }
}

// MARK: - Testing hooks

#if DEBUG
extension HighlightsSheet {
    /// The title `ReaderSheetChrome` is built with.
    var sheetChromeTitleForTesting: String { "Annotations" }

    /// The seeded / currently-active filter.
    var activeFilterForTesting: HighlightsSheetFilter { activeFilter }

    /// The filter-chip set, in render order.
    var filterChipsForTesting: [HighlightsSheetFilter] { HighlightsSheetFilter.allCases }

    /// The trailing slot ships exactly one button — the export button.
    var trailingButtonCountForTesting: Int { 1 }

    /// `HighlightsSheet` ships the designed export button.
    var hasExportButtonForTesting: Bool { true }

    /// `HighlightsSheet` ships NO import button — the import affordance
    /// is deferred to needs-design #963 (round-2 finding 2).
    var hasImportButtonForTesting: Bool { false }

    /// The empty-state title a filter would show.
    func emptyTitleForTesting(_ filter: HighlightsSheetFilter) -> String {
        emptyTitle(filter)
    }

    /// Runs the exact record load the sheet's `.task` runs, then returns
    /// the `AnnotationStreamBuilder` counts — for the count-badge test.
    /// Returns the value rather than mutating `@State` (not observable
    /// outside a render tree).
    func loadCountsForTesting() async -> [HighlightsSheetFilter: Int] {
        let (h, a) = await loadRecordsForTesting()
        return AnnotationStreamBuilder.counts(highlights: h, annotations: a)
    }

    /// Runs the load, then returns the card stream for `filter`.
    func loadStreamForTesting(filter: HighlightsSheetFilter) async -> [AnnotationStreamItem] {
        let (h, a) = await loadRecordsForTesting()
        return AnnotationStreamBuilder.stream(highlights: h, annotations: a, filter: filter)
    }

    /// The shared record-load both testing hooks use.
    private func loadRecordsForTesting() async -> ([HighlightRecord], [AnnotationRecord]) {
        let persistence = PersistenceActor(modelContainer: modelContainer)
        let hVM = HighlightListViewModel(
            bookFingerprintKey: bookFingerprintKey,
            store: persistence, totalTextLengthUTF16: nil
        )
        let aVM = AnnotationListViewModel(
            bookFingerprintKey: bookFingerprintKey, store: persistence
        )
        await hVM.loadHighlights()
        await aVM.loadAnnotations()
        return (hVM.highlights, aVM.annotations)
    }
}
#endif

// MARK: - Original Readr reader inspector presentation (MIT attribution in docs/readr-ui/READR_NOTICE.md)

extension HighlightsSheet {
    /// One chapter's rows, in the order of the book.
    struct ChapterGroup: Identifiable {
        let id: Int
        let title: String?
        let items: [AnnotationStreamItem]
    }

    func chapterGroups(_ stream: [AnnotationStreamItem]) -> [ChapterGroup] {
        let index = { ReaderChapterLookup.index(of: $0, in: tocEntries) }
        return Dictionary(grouping: AnnotationStreamBuilder.bookOrder(stream, chapterIndex: index)) {
            index($0.locator) ?? -1
        }
        .sorted { $0.key < $1.key }
        .map { ChapterGroup(id: $0.key, title: $0.key < 0 ? nil : tocEntries[$0.key].title, items: $0.value) }
    }

    var notesPanel: some View {
        let stream = currentStream
        return Group {
            if isReaderColumn {
                VStack(spacing: 0) {
                    columnHeader(stream)
                    notesList(stream)
                }
                .background(ReadrPalette(theme: theme).canvas.ignoresSafeArea())
            } else {
                NavigationStack {
                    notesList(stream)
                        .navigationTitle("Highlights")
                        // Counts what the list shows. It used to give the book's total above an empty filter.
                        .navigationSubtitle(stream.isEmpty ? Text(verbatim: "") : countLabel(stream.count))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            if showsCloseButton {
                                ToolbarItem(placement: .cancellationAction) { ReaderPanelCloseButton(action: onDismiss) }
                            }
                            ToolbarItemGroup(placement: .primaryAction) { panelActions }
                        }
                }
            }
        }
    }

    private func columnHeader(_ stream: [AnnotationStreamItem]) -> some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Highlights").font(.headline).accessibilityAddTraits(.isHeader)
                if !stream.isEmpty {
                    countLabel(stream.count).font(.footnote).foregroundStyle(ReadrPalette(theme: theme).muted)
                }
            }
            Spacer(minLength: 0)
            panelActions
                .labelStyle(.iconOnly)
                .font(.body)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .foregroundStyle(ReadrPalette(theme: theme).ink)
        .tint(ReadrPalette(theme: theme).ink)
    }

    @ViewBuilder
    private var panelActions: some View {
        if let onAsk {
            Button(action: onAsk) { Label("Ask", systemImage: "sparkles") }
                .accessibilityIdentifier("readrInspectorTabAI")
        }
        AnnotationExportMenu { format in Task { await exportAnnotations(format: format) } }
        AnnotationFilterMenu(filter: $activeFilter)
    }

    private func notesList(_ stream: [AnnotationStreamItem]) -> some View {
        let palette = ReadrPalette(theme: theme)
        return Group {
            if !didLoad {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if stream.isEmpty {
                emptyState
            } else {
                List {
                    if onCreateArticle != nil {
                        createArticleButton.listRowBackground(palette.elevated)
                    }
                    ForEach(chapterGroups(stream)) { group in
                        Section {
                            ForEach(group.items) { item in
                                row(for: item).listRowBackground(palette.elevated)
                            }
                        } header: {
                            if let title = group.title { Text(title) }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .readerNativePanel(theme)
        // Named here and not on the whole panel: SwiftUI merges a container into an only-child
        // container and keeps the outer identifier, `readrReaderInspector`.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("highlightsSheet")
    }

    private func countLabel(_ count: Int) -> Text {
        switch activeFilter {
        case .highlights: Text("\(count) highlights")
        case .notes: Text("\(count) notes")
        case .all, .bookmarks: Text("\(count) items")
        }
    }

    private func row(for item: AnnotationStreamItem) -> some View {
        AnnotationListRow(
            item: item, theme: theme, metaLabel: AnnotationListRow.pageLabel(for: item.locator),
            menuLabel: moreButtonLabel(for: item),
            onOpen: {
                switch item {
                case .highlight(let record): navigateHighlight(record)
                case .standalone(let record): onNavigate(record.locator)
                }
                onDismiss()
            },
            onEdit: { edit(item) }, onCopy: { copy(item) }, onDelete: { await performDelete(item) })
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(activeFilter == .all ? String(localized: "No highlights yet") : emptyTitle(activeFilter),
                  systemImage: activeFilter == .bookmarks ? "bookmark" : "highlighter")
                // On the heading: a container here is `highlightsSheet`'s only child and would lose its name.
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(emptyStateIdentifier)
        } description: {
            Text(activeFilter == .all
                 ? String(localized: "Select any passage while reading and pick a color — it appears here instantly.")
                 : emptyBody(activeFilter))
        } actions: {
            if onCreateArticle != nil, activeFilter == .all { createArticleButton }
        }
    }

    private var createArticleButton: some View {
        Button { createArticle() } label: { Label("Create Article", systemImage: "sparkles") }
            .tint(ReadrPalette(theme: theme).iris)
            .accessibilityIdentifier("notes.createArticle")
    }

    private func createArticle() {
        guard let onCreateArticle else { return }
        guard !highlights.isEmpty || !annotations.isEmpty else {
            showArticleGuidance = true
            return
        }
        let payload = AnnotationExporter.buildPayload(
            highlights: highlights, bookmarks: [], notes: annotations,
            bookTitle: readerBookTitle ?? String(localized: "Highlights"), bookAuthor: nil)
        guard let data = try? AnnotationExporter.export(payload: payload, format: .markdown),
              let markdown = String(data: data, encoding: .utf8) else {
            exportMessage = String(localized: "Could not prepare highlights.")
            return
        }
        onCreateArticle(String(localized: "Create an article from these highlights and notes:") + "\n\n" + markdown)
    }
}

struct AnnotationFilterMenu: View {
    @Binding var filter: HighlightsSheetFilter

    var body: some View {
        Menu {
            ForEach(HighlightsSheetFilter.allCases) { choice in
                Button { filter = choice } label: {
                    if choice == filter {
                        Label(LocalizedStringKey(choice.rawValue), systemImage: "checkmark")
                    } else {
                        Text(LocalizedStringKey(choice.rawValue))
                    }
                }
                .accessibilityIdentifier("highlightsSheetFilter\(choice.rawValue)")
            }
        } label: {
            Label("Filter annotations", systemImage: filter == .all
                  ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        // In the label: a toolbar button on an iPhone does not pass on a menu's value.
        .accessibilityLabel(Text("\(Text("Filter annotations")), \(Text(LocalizedStringKey(filter.rawValue)))"))
        .accessibilityIdentifier("readrHighlightsFilterMenu")
    }
}

struct AnnotationExportMenu: View {
    let export: (ExportFormat) -> Void

    var body: some View {
        Menu {
            Button { export(.markdown) } label: { Label("Share Markdown", systemImage: "doc.on.doc") }
                .accessibilityIdentifier("annotationsExportMarkdown")
            Button { export(.json) } label: { Label("Share JSON", systemImage: "curlybraces") }
                .accessibilityIdentifier("annotationsExportJSON")
        } label: {
            Label("Share annotations", systemImage: "square.and.arrow.up")
        }
        .accessibilityIdentifier("annotationsExportButton")
    }
}

extension EnvironmentValues {
    /// The highlights inside `.inspector`, whose content is part of the reader's own navigation stack.
    /// A second stack in there closed the highlights as they opened and brought back the app's tab
    /// bar (iOS 27.2). On an iPhone too: the inspector's content is built there beside the sheet.
    @Entry var isReaderColumn = false
}
