import SwiftUI
struct YueduHostHomeSections: View {
    let books: [LibraryBookItem]
    let continueBooks: [LibraryBookItem]
    let recentBooks: [LibraryBookItem]
    let collections: [CollectionRecord]
    let openCollection: (String) -> Void
    let openArticles: () -> Void
    let openBook: (LibraryBookItem) -> Void
    let contextActions: (LibraryBookItem) -> AnyView
    @ObservedObject private var store = HomePageStore.shared
    @State private var editing = false
    @State private var width: CGFloat = 0
    @State private var selectedSection: UUID?
    @State private var showLayouts = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var liveCollections: [CollectionSummary] {
        collections.map { record in
            CollectionSummary(id: record.name, title: record.name,
                              cards: books.filter { $0.collectionNames.contains(record.name) }.map(HomeCardContent.init(book:)),
                              bookCount: record.bookCount, sourceName: String(localized: "Library"))
        }
    }
    private var entries: [HomeSectionEntry] {
        let page = store.page ?? HomePageStore.initialPage
        return page.sections.map { section in
            let source: [LibraryBookItem]
            switch section.binding {
            case .continueReading: source = continueBooks
            case .latest: source = recentBooks
            case .bookshelf: source = books
            default: source = []
            }
            let group = HomeSectionGroup(section: section, cards: source.map(HomeCardContent.init(book:)), collections: liveCollections)
            return HomeSectionEntry(section: section, homeGroup: group, editableIndex: page.editableSections.firstIndex { $0.id == section.id })
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Library").font(.title2.bold())
                Spacer()
                Button(action: openArticles) { Image(systemName: "doc.text.magnifyingglass") }
                    .accessibilityLabel("Read article")
                if store.canEdit {
                    Button(editing ? String(localized: "Done") : String(localized: "Edit")) {
                        withAnimation(reduceMotion ? nil : DSAnimation.homeEditMorph) { editing.toggle() }
                    }.accessibilityIdentifier("yueduHomeEdit")
                }
                if editing {
                    Menu {
                        Button("All Books") { add(.bookshelf) }
                        Button("Recently Added") { add(.latest) }
                        Button("Continue Reading") { add(.continueReading) }
                    } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add section")
                }
            }.padding(.horizontal, DSSpacing.lg)
            ForEach(entries) { entry in
                let identifiers = YueduHomeSectionIdentifiers(
                    section: entry.section, sections: (store.page ?? HomePageStore.initialPage).sections)
                HomeSectionSlot(entry: entry, isEditing: editing, pageWidth: width, count: store.page?.editableSections.count ?? 0,
                                openSettings: { selectedSection = $0; showLayouts = true }) { group in
                    VStack(alignment: .leading, spacing: DSSpacing.md) {
                        Text(group.section.editorTitle()).font(DSFont.title2.weight(.bold))
                            .padding(.horizontal, DSSpacing.lg)
                            .accessibilityAddTraits(.isHeader)
                        if group.section.layout.style.drawsLists {
                            HomeSectionLists(layout: group.section.layout, collections: group.collections,
                                             contents: Dictionary(uniqueKeysWithValues: group.collections.map { ($0.id, HomeRowContent(cards: $0.cards)) }),
                                             open: { openCollection($0.id) },
                                             openBook: { card, _ in if let book = card.shelfBook { openBook(book) } })
                        } else {
                            HomeSectionCards(layout: group.section.layout, cards: group.cards,
                                             rowID: group.section.id.uuidString, hasShowAll: false,
                                             open: { card, _ in if let book = card.shelfBook { openBook(book) } }, contextActions: contextActions,
                                             cardIdentifierPrefix: identifiers.cardPrefix)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(identifiers.shelf)
                    .accessibilityValue(yueduSourceLocalized(group.section.layout.style.titleKey))
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .homeEditMorph(editing)
        .sheet(isPresented: $showLayouts) {
            NavigationStack {
                if let id = selectedSection, let section = store.page?.sections.first(where: { $0.id == id }) {
                    HomeLayoutChoicePage(choices: HomeLayoutStyle.allCases, current: section.layout,
                                         sample: HomeLayoutSample(liveCards: books.map(HomeCardContent.init(book:)),
                                                                  liveCollections: liveCollections)) { style in
                        store.edit { $0.setLayout(HomeSectionLayout(style: style), section: id) }
                        showLayouts = false
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showLayouts = false } }
                        ToolbarItem(placement: .primaryAction) {
                            Button("Remove", role: .destructive) {
                                store.edit { $0.removeSection(id) }; showLayouts = false
                            }
                        }
                    }
                }
            }
        }
    }
    private func add(_ binding: HomeSectionBinding) {
        store.edit { $0.appendSection(HomeSection(layout: HomeSectionLayout(style: .row), binding: binding)) }
    }
}


// Keep the existing shelf/card contract on one eligible section per binding.
// Additional editable sections use their persisted identity, without duplicate IDs.
struct YueduHomeSectionIdentifiers: Equatable {
    let shelf: String
    let cardPrefix: String

    init(section: HomeSection, sections: [HomeSection]) {
        let firstBookSection = sections.first {
            $0.isEnabled && !$0.layout.style.drawsLists && $0.binding == section.binding
        }
        if section.isEnabled, !section.layout.style.drawsLists, firstBookSection?.id == section.id {
            switch section.binding {
            case .continueReading:
                shelf = "continueReadingRail"; cardPrefix = "continueCard_"; return
            case .latest:
                shelf = "recentlyAddedRail"; cardPrefix = "recentCard_"; return
            default: break
            }
        }
        shelf = "yueduHomeSection.\(section.id.uuidString)"
        cardPrefix = "home.card.\(section.id.uuidString).library."
    }
}
