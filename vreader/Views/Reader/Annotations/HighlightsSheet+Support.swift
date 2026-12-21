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
        var best: Int?
        if let offset = locator.charOffsetUTF16 {
            for (i, e) in tocEntries.enumerated() {
                if let o = e.locator.charOffsetUTF16, o <= offset { best = i }
            }
        } else if let page = locator.page {
            for (i, e) in tocEntries.enumerated() {
                if let p = e.locator.page, p <= page { best = i }
            }
        } else if let href = locator.href {
            for (i, e) in tocEntries.enumerated() {
                if e.locator.href == href { best = i }
            }
        }
        guard let index = best else { return nil }
        return tocEntries[index].title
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
    // Source: Readr NotesPanel / NotesHeaderActions and AnnotationListView.
    var readrNotesPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            readrNotesHeader
            VStack(alignment: .leading, spacing: 12) {
                readrNotesHeaderActions
                if didLoad && highlights.isEmpty && annotations.isEmpty && activeFilter == .all {
                    ContentUnavailableView {
                        Label("No highlights yet", systemImage: "highlighter")
                            .foregroundStyle(ReadrPalette(theme: theme).ink)
                    } description: {
                        Text("Select any passage while reading and pick a color — it appears here instantly.")
                            .foregroundStyle(ReadrPalette(theme: theme).muted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("highlightsEmptyState")
                } else {
                    scrollableStream
                }
            }
            // The compact inspector has no tabs, so this panel is its only
            // child. SwiftUI merges a container into an only-child container
            // and keeps the outer identifier. Naming the content, next to the
            // header, keeps this one and `readrReaderInspector` apart.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("highlightsSheet")
        }
        // A sheet needs room for its grabber and rounded corners, as in the
        // Appearance sheet. The column lines up with the inspector tabs.
        .padding(.horizontal, showsCloseButton ? 20 : 14)
        .padding(.top, showsCloseButton ? 20 : 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ReadrPalette(theme: theme).paper)
        .readrReaderScheme(theme)
    }

    /// Title, filter and Done on one baseline, with 44pt targets.
    private var readrNotesHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Highlights")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                    .accessibilityAddTraits(.isHeader)
                if let count = filterCounts[.all], count > 0 {
                    Text("\(count) highlights")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
            }
            Spacer(minLength: 0)
            readrFilterMenu
            if showsCloseButton {
                Button(action: onDismiss) {
                    Text("Done")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("sheetCloseButton")
            }
        }
    }

    // Existing VReader filters remain available, without a separate row.
    private var readrFilterMenu: some View {
        Button {
            presentingFilter = true
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Filter annotations")
        .accessibilityValue(LocalizedStringKey(activeFilter.rawValue))
        .accessibilityIdentifier("readrHighlightsFilterMenu")
        .popover(isPresented: $presentingFilter) {
            ViewThatFits(in: .vertical) {
                filterChoices.fixedSize(horizontal: false, vertical: true)
                ScrollView { filterChoices }
            }
            .frame(width: 248)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(ReadrPalette(theme: theme).elevated)
        }
    }

    private var filterChoices: some View {
        VStack(spacing: 0) {
            ForEach(HighlightsSheetFilter.allCases) { filter in
                Button {
                    activeFilter = filter
                    presentingFilter = false
                } label: {
                    HStack {
                        Text(LocalizedStringKey(filter.rawValue))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if activeFilter == filter {
                            Image(systemName: "checkmark").accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(activeFilter == filter ? .isSelected : [])
                .accessibilityIdentifier("highlightsSheetFilter\(filter.rawValue)")
            }
        }
        .readrReaderScheme(theme)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var readrNotesHeaderActions: some View {
        HStack(spacing: 8) {
            if let onCreateArticle {
                Button {
                    guard !highlights.isEmpty || !annotations.isEmpty else {
                        showArticleGuidance = true
                        return
                    }
                    // Reuse the existing Markdown exporter and Ask draft;
                    // no new AI request or provider is introduced.
                    let payload = AnnotationExporter.buildPayload(
                        highlights: highlights, bookmarks: [], notes: annotations,
                        bookTitle: readerBookTitle ?? String(localized: "Highlights"), bookAuthor: nil)
                    guard let data = try? AnnotationExporter.export(payload: payload, format: .markdown),
                          let markdown = String(data: data, encoding: .utf8) else {
                        exportMessage = String(localized: "Could not prepare highlights.")
                        return
                    }
                    onCreateArticle(String(localized: "Create an article from these highlights and notes:") + "\n\n" + markdown)
                } label: {
                    HStack(spacing: 7) {
                        Text("✦")
                        Text("Create Article")
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(ReadrPalette(theme: theme).onIris)
                    .padding(.vertical, 9)
                    .padding(.horizontal, 15)
                    .frame(maxWidth: .infinity)
                    .background(ReadrPalette(theme: theme).iris, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("notes.createArticle")
            }
            Menu {
                Button {
                    Task { await exportAnnotations(format: .markdown) }
                } label: {
                    Label("Share Markdown", systemImage: "doc.on.doc")
                }
                Button {
                    Task { await exportAnnotations() }
                } label: {
                    Label("Share JSON", systemImage: "square.and.arrow.up")
                }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .padding(.vertical, 9)
                    .padding(.horizontal, 12)
                    .overlay(RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(ReadrPalette(theme: theme).line, lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Share annotations")
            .accessibilityIdentifier("annotationsExportButton")
        }
    }

}
