// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Reader/ReaderTOCViews.swift (ReaderTOCView, ReaderTOCFilter) and
// SharedUI/Components/ChapterListOrder.swift.
// Host changes: page numbers are the PDF's own, or the EPUB positions Readium counts; a format
// that has neither shows none. The vertical Chinese layout and the marks of Yuedu's book
// sources are left out.
#if canImport(UIKit)
import SwiftUI

private final class YueduChapterNode<Item> {
    let item: Item
    var children: [YueduChapterNode<Item>] = []
    init(_ item: Item) { self.item = item }
}

enum YueduChapterOrder: String, CaseIterable, Identifiable {
    case ascending, descending

    var id: Self { self }

    var title: String {
        switch self {
        case .ascending: yueduReaderText("First to last")
        case .descending: yueduReaderText("Last to first")
        }
    }

    /// Descending keeps each heading above the entries nested under it and reverses every level
    /// on its own, so a volume's chapters stay under that volume.
    func arranged<Item>(_ items: [Item], level: (Item) -> Int) -> [Item] {
        guard self == .descending, items.count > 1 else { return items }
        typealias Node = YueduChapterNode<Item>
        var roots: [Node] = []
        var ancestors: [Node] = []
        for item in items {
            while ancestors.count > max(level(item), 0) { ancestors.removeLast() }
            let node = Node(item)
            if let parent = ancestors.last { parent.children.append(node) } else { roots.append(node) }
            ancestors.append(node)
        }
        var result: [Item] = []
        func appendReversed(_ nodes: [Node]) {
            for node in nodes.reversed() {
                result.append(node.item)
                appendReversed(node.children)
            }
        }
        appendReversed(roots)
        return result
    }

    /// Kept per book: the order is about one book, not a reading habit.
    private static let descendingBooksKey = "readerContentsDescendingBooks"

    static func stored(for book: String, defaults: UserDefaults = .standard) -> Self {
        (defaults.stringArray(forKey: descendingBooksKey) ?? []).contains(book) ? .descending : .ascending
    }

    func store(for book: String, defaults: UserDefaults = .standard) {
        var books = defaults.stringArray(forKey: Self.descendingBooksKey) ?? []
        books.removeAll { $0 == book }
        if self == .descending { books.append(book) }
        defaults.set(books, forKey: Self.descendingBooksKey)
    }
}

/// The pages of a book whose text has none of its own.
///
/// An EPUB's pages follow the screen and the text size, so they cannot number its contents. The
/// positions here are Readium's: 1,024 bytes of a chapter as stored in the file. They stay the
/// same on every device and at every size.
struct ReaderBookPositions: Equatable, Sendable {
    /// The first position of every reading item, by href.
    let starts: [String: Int]
    let counts: [String: Int]
    let total: Int

    nonisolated init(items: [(href: String, bytes: Int)]) {
        var starts: [String: Int] = [:], counts: [String: Int] = [:], next = 1
        for item in items {
            let count = max(1, (item.bytes + 1023) / 1024)
            if starts[item.href] == nil {
                starts[item.href] = next
                counts[item.href] = count
            }
            next += count
        }
        self.starts = starts
        self.counts = counts
        total = next - 1
    }

    nonisolated func page(of locator: Locator) -> Int? {
        guard let href = locator.href, let start = starts[href], let count = counts[href] else { return nil }
        return start + min(count - 1, Int(max(0, locator.progression ?? 0) * Double(count)))
    }

    /// Nil when the file's own chapters cannot be found, rather than wrong numbers.
    static func read(epub url: URL, spineHrefs: [String]) async -> ReaderBookPositions? {
        guard !spineHrefs.isEmpty, let zip = try? ZIPReader(fileURL: url) else { return nil }
        let entries = await zip.listEntries()
        let sizes = Dictionary(entries.map { ($0.path, Int($0.compressedSize)) }, uniquingKeysWith: { _, last in last })
        var items: [(href: String, bytes: Int)] = []
        for href in spineHrefs {
            let file = String(href.prefix { $0 != "#" })
            let path = file.removingPercentEncoding ?? file
            // Hrefs are relative to the package file, which usually has a folder of its own.
            guard let bytes = sizes[path] ?? sizes.first(where: { $0.key.hasSuffix("/" + path) })?.value
            else { return nil }
            items.append((href, bytes))
        }
        return ReaderBookPositions(items: items)
    }
}

struct YueduReaderContents: View {
    let bookTitle: String
    let bookKey: String
    let entries: [TOCEntry]
    let isLoaded: Bool
    let currentEntryID: String?
    let currentPage: Int?
    let totalPages: Int?
    let page: (Locator) -> Int?
    let onSelect: (TOCEntry) -> Void
    let onSearchBook: () -> Void
    let onDismiss: () -> Void

    @State private var query = ""
    @State private var chosenOrder: YueduChapterOrder?

    private var order: YueduChapterOrder { chosenOrder ?? .stored(for: bookKey) }

    /// Once per body: every row reads this list, never the filter itself.
    private var shown: [TOCEntry] {
        let ordered = order.arranged(entries, level: \.level)
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? ordered : ordered.filter { $0.title.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        let shown = shown
        NavigationStack {
            content(shown)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.groupedBackground)
                .navigationTitle(Text(verbatim: bookTitle))
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if entries.count > 1 { orderMenu }
                        Button(yueduReaderText("Done"), systemImage: "checkmark", action: onDismiss)
                            .accessibilityIdentifier("yueduContentsDone")
                    }
                }
                .readerRowFilter($query, isOffered: !entries.isEmpty,
                                 prompt: Text(verbatim: yueduReaderText("Search chapters")))
        }
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yueduReaderContents")
    }

    private var orderMenu: some View {
        Menu {
            Picker(yueduReaderText("Order"), selection: Binding(get: { order }, set: { choice in
                chosenOrder = choice
                choice.store(for: bookKey)
            })) {
                ForEach(YueduChapterOrder.allCases) { Text(verbatim: $0.title).tag($0) }
            }
        } label: {
            Label(yueduReaderText("Order"), systemImage: "arrow.up.arrow.down")
        }
        .accessibilityIdentifier("yueduContentsOrder")
    }

    @ViewBuilder
    private func content(_ shown: [TOCEntry]) -> some View {
        if entries.isEmpty && !isLoaded {
            ProgressView()
        } else if entries.isEmpty {
            ContentUnavailableView {
                Label(yueduReaderText("No contents"), systemImage: "list.bullet")
            } description: {
                Text(verbatim: yueduReaderText("This book has no table of contents."))
            } actions: {
                Button(yueduReaderText("Search book"), action: onSearchBook).buttonStyle(.bordered)
            }
        } else if shown.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            list(shown)
        }
    }

    private func list(_ shown: [TOCEntry]) -> some View {
        ScrollViewReader { proxy in
            List {
                if let currentPage, let totalPages, query.isEmpty {
                    Text(verbatim: yueduReaderText("Page \(currentPage) of \(totalPages)"))
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                ForEach(shown) { row($0) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .task(id: order) {
                guard query.isEmpty, let currentEntryID else { return }
                proxy.scrollTo(currentEntryID, anchor: .center)
            }
        }
    }

    private func row(_ entry: TOCEntry) -> some View {
        let isCurrent = entry.id == currentEntryID
        return Button { onSelect(entry) } label: {
            HStack(spacing: DSSpacing.md) {
                Text(verbatim: entry.title)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                    .multilineTextAlignment(.leading)
                    .padding(.leading, CGFloat(entry.level) * DSSpacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let page = page(entry.locator) {
                    Text(verbatim: page.formatted())
                        .font(DSFont.subheadline.monospacedDigit())
                        .foregroundStyle(DSColor.textSecondary)
                }
            }
            .padding(.vertical, DSSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(entry.id)
        .listRowBackground(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(isCurrent ? Color.primary.opacity(0.07) : Color.clear)
                .padding(.horizontal, DSSpacing.sm)
        )
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("yueduContentsRow")
    }
}
#endif
