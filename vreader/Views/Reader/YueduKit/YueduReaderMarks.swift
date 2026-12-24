// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Reader/ReaderBookmarkListView.swift, BookmarkSelectionList.swift and
// ReaderBookmarkChapterGroup.swift.
// Host changes: the rows come from the host's bookmarks, highlights and notes, so a note
// without a highlight is listed here too, and a highlight keeps its colour.
#if canImport(UIKit)
import SwiftUI

/// A bookmark, a highlight or a note, as one card.
struct YueduMark: Identifiable, Equatable {
    enum Source: Equatable {
        case bookmark
        case highlight(HighlightRecord)
        case note
    }

    let id: UUID
    let source: Source
    let locator: Locator
    let text: String?
    let note: String?
    let date: Date
}

struct YueduMarkGroup: Identifiable {
    /// The chapter's place in the contents; -1 before the first or without contents.
    let id: Int
    let marks: [YueduMark]

    /// Chapters and the marks inside them, both in reading order.
    static func group(_ marks: [YueduMark], chapter: (Locator) -> Int?) -> [YueduMarkGroup] {
        Dictionary(grouping: marks) { chapter($0.locator) ?? -1 }
            .map { key, marks in
                YueduMarkGroup(id: key, marks: marks.sorted {
                    $0.locator.isBefore($1.locator) ?? ($0.date < $1.date)
                })
            }
            .sorted { $0.id < $1.id }
    }
}

struct YueduReaderMarks: View {
    private enum Segment: Hashable { case bookmark, highlight }

    let bookTitle: String
    let bookmarks: BookmarkListViewModel
    let highlights: HighlightListViewModel
    let notes: AnnotationListViewModel
    let chapter: (Locator) -> Int?
    let chapterTitle: (Int) -> String?
    let page: (Locator) -> Int?
    /// The book's words at a bookmark, which is saved without any.
    let excerpt: @MainActor (Locator) async -> String?
    let onSelect: (YueduMark) -> Void
    let onSelectChapter: (Int) -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var segment = Segment.bookmark
    @State private var selection = Set<UUID>()
    @State private var editMode = EditMode.inactive
    @State private var isLoaded = false
    @State private var excerpts: [UUID: String] = [:]

    private var isEditing: Bool { editMode.isEditing }

    private var marks: [YueduMark] {
        switch segment {
        case .bookmark:
            bookmarks.bookmarks.map {
                YueduMark(id: $0.bookmarkId, source: .bookmark, locator: $0.locator,
                          text: $0.title.flatMap { $0.isEmpty ? nil : $0 } ?? $0.locator.textQuote ?? excerpts[$0.bookmarkId],
                          note: nil, date: $0.createdAt)
            }
        case .highlight:
            highlights.highlights.map {
                YueduMark(id: $0.highlightId, source: .highlight($0), locator: $0.locator,
                          text: $0.selectedText, note: $0.note, date: $0.createdAt)
            } + notes.annotations.map {
                YueduMark(id: $0.annotationId, source: .note, locator: $0.locator,
                          text: $0.locator.textQuote, note: $0.content, date: $0.createdAt)
            }
        }
    }

    private var errorMessage: String? {
        bookmarks.errorMessage ?? highlights.errorMessage ?? notes.errorMessage
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker(yueduReaderText("Bookmarks & highlights"), selection: $segment) {
                    Text(verbatim: yueduReaderText("Bookmarks")).tag(Segment.bookmark)
                    Text(verbatim: yueduReaderText("Highlights")).tag(Segment.highlight)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, DSSpacing.lg)
                .padding(.vertical, DSSpacing.sm)
                .accessibilityIdentifier("yueduMarksSegments")
                if let errorMessage {
                    Text(verbatim: errorMessage).font(DSFont.footnote).foregroundStyle(DSColor.destructive)
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(DSColor.groupedBackground)
            .navigationTitle(Text(verbatim: bookTitle))
            .toolbarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .environment(\.editMode, $editMode)
            .onChange(of: segment) { selection.removeAll() }
            .onChange(of: isEditing) { _, editing in if !editing { selection.removeAll() } }
        }
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yueduReaderMarks")
        .task {
            await bookmarks.loadBookmarks()
            await highlights.loadHighlights()
            await notes.loadAnnotations()
            isLoaded = true
            for bookmark in bookmarks.bookmarks
            where (bookmark.title ?? "").isEmpty && bookmark.locator.textQuote == nil {
                guard !Task.isCancelled else { return }
                excerpts[bookmark.bookmarkId] = await excerpt(bookmark.locator)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(isEditing ? yueduReaderText("Done") : yueduReaderText("Edit"),
                   systemImage: isEditing ? "xmark" : "checklist") {
                withAnimation(reduceMotion ? nil : DSAnimation.standard) {
                    editMode = isEditing ? .inactive : .active
                }
            }
            .accessibilityIdentifier("yueduMarksEdit")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(yueduReaderText("Done"), systemImage: "checkmark", action: onDismiss)
                .accessibilityIdentifier("yueduMarksDone")
        }
        ToolbarItemGroup(placement: .bottomBar) {
            if isEditing {
                Text(verbatim: yueduReaderText("\(selection.count) selected"))
                    .font(DSFont.subheadline)
                    .foregroundStyle(DSColor.textSecondary)
                    .fixedSize()
                Spacer()
                Button(yueduReaderText("Delete"), systemImage: "trash") {
                    let chosen = marks.filter { selection.contains($0.id) }
                    selection.removeAll()
                    Task { for mark in chosen { await delete(mark) } }
                }
                .disabled(selection.isEmpty)
                .accessibilityIdentifier("yueduMarksDeleteSelected")
            }
        }
    }

    private func delete(_ mark: YueduMark) async {
        switch mark.source {
        case .bookmark: await bookmarks.removeBookmark(bookmarkId: mark.id)
        case .highlight: await highlights.removeHighlight(highlightId: mark.id)
        case .note: await notes.removeAnnotation(annotationId: mark.id)
        }
    }

    @ViewBuilder
    private var content: some View {
        let marks = marks
        if !isLoaded {
            ProgressView()
        } else if marks.isEmpty {
            if segment == .bookmark {
                ContentUnavailableView(yueduReaderText("No bookmarks"), systemImage: "bookmark",
                    description: Text(verbatim: yueduReaderText("Tap More below, then Add bookmark, to keep your place.")))
            } else {
                ContentUnavailableView(yueduReaderText("No highlights"), systemImage: "highlighter",
                    description: Text(verbatim: yueduReaderText("Select text while reading to highlight it or add a note.")))
            }
        } else {
            list(YueduMarkGroup.group(marks, chapter: chapter))
        }
    }

    private func list(_ groups: [YueduMarkGroup]) -> some View {
        List(selection: $selection) {
            ForEach(groups) { group in
                Section {
                    ForEach(group.marks) { mark in
                        card(mark)
                            .listRowInsets(EdgeInsets(top: DSSpacing.xs, leading: DSSpacing.lg,
                                                      bottom: DSSpacing.xs, trailing: DSSpacing.lg))
                            .listRowSeparator(.hidden)
                            .listRowBackground(
                                RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous)
                                    .fill(DSColor.surface)
                                    .padding(.vertical, DSSpacing.xs)
                            )
                            .swipeActions(edge: .trailing) { deleteButton(mark) }
                    }
                } header: {
                    header(group)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func header(_ group: YueduMarkGroup) -> some View {
        if let name = chapterTitle(group.id), !name.isEmpty {
            let title = Text(verbatim: name)
                .font(DSFont.title3)
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            Group {
                if isEditing {
                    title.accessibilityAddTraits(.isHeader)
                } else {
                    Button { onSelectChapter(group.id) } label: { title }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: DSSpacing.lg, leading: DSSpacing.lg,
                                      bottom: DSSpacing.sm, trailing: DSSpacing.lg))
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Card

    private func card(_ mark: YueduMark) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.sm) {
            if isEditing {
                cardContent(mark)
            } else {
                Button { onSelect(mark) } label: { cardContent(mark) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("yueduMarkCard")
                Menu { deleteButton(mark) } label: {
                    Image(systemName: "ellipsis")
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textSecondary)
                        .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(yueduReaderText("More"))
            }
        }
        .padding(.vertical, DSSpacing.md)
        .padding(.leading, DSSpacing.md)
        .padding(.trailing, isEditing ? DSSpacing.md : DSSpacing.xs)
    }

    private func deleteButton(_ mark: YueduMark) -> some View {
        Button(yueduReaderText("Delete"), systemImage: "trash", role: .destructive) {
            Task { await delete(mark) }
        }
    }

    private func cardContent(_ mark: YueduMark) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.xs) {
                icon(mark).accessibilityHidden(true)
                Text(verbatim: metaText(mark))
            }
            .font(DSFont.footnote)
            .foregroundStyle(DSColor.textSecondary)
            if let text = mark.text ?? chapter(mark.locator).flatMap(chapterTitle) {
                Text(verbatim: text)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            if let note = mark.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                Label { Text(verbatim: note) } icon: { Image(systemName: "note.text") }
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func icon(_ mark: YueduMark) -> some View {
        switch mark.source {
        case .bookmark: Image(systemName: "bookmark")
        case .highlight(let record):
            Image(systemName: "highlighter")
                .foregroundStyle(HighlightSwatch.color(for: record.color))
        case .note: Image(systemName: "note.text")
        }
    }

    private func metaText(_ mark: YueduMark) -> String {
        let date = mark.date.formatted(.relative(presentation: .named))
        guard let page = page(mark.locator) else { return date }
        return "\(date) · \(yueduReaderText("Page \(page)"))"
    }
}
#endif
