// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Explore/Home/ExploreHome.swift.
// Host changes: the window's own navigation stack and title (LibraryView) are over this page, so
// it pushes values on that stack; rows read the host's sources (`HomeModel`). Left out with the
// features they open: the genres button (no module gives genres), metadata languages, the
// browser and the store's card carousel.
import SwiftUI

struct ExploreHome: View {
    let library: HomeLibrary
    let isLibraryEmpty: Bool
    let coverVersion: Int
    @Binding var path: NavigationPath
    @Binding var position: ScrollPosition
    let toolbarActions: HomeToolbarActions
    let openBook: (LibraryBookItem) -> Void
    /// A catalog's book read from its card's long press: `isTransient` until the reader keeps it.
    let openCatalogBook: (_ book: LibraryBookItem, _ isTransient: Bool) -> Void
    let openArticles: () -> Void
    let bookMenu: (LibraryBookItem) -> AnyView
    let refreshLibrary: () async -> Void
    let onEditingChange: (Bool) -> Void

    @StateObject private var model = HomeModel()
    @StateObject private var catalogActions = CatalogActionModel()
    @ObservedObject private var pageStore = HomePageStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor

    /// The sections drawn as cards to show, hide, reorder and open.
    @State private var isEditing = false
    /// The editor's bars: `isEditing`, but set without the morph's animation (`setEditing(_:)`).
    @State private var showsEditorBars = false
    @State private var addsSection = false
    /// The section just added, brought into view: it is at the end of the home.
    @State private var addedSection: UUID?
    /// Set as the home is edited or done, until the reader drags the page: the page keeps to
    /// its end, where Edit Home and Done are, while the other mode lays out.
    @State private var followsEnd = false
    /// The safe area under the page: the tab bar's, or the add bar's while the home is edited.
    @State private var bottomInset: CGFloat = 0
    /// The page's width, which each section keeps in its card while the home is edited.
    @State private var pageWidth: CGFloat = 0

    /// The top of the home, where another configuration opens.
    private static let top = "home.top"

    private var sections: [HomeSection] { pageStore.page?.sections ?? [] }

    /// One list in and out of the editor, so the morph changes no section's place in it.
    private var entries: [HomeSectionEntry] {
        let editable = pageStore.page?.editableSections.map(\.id) ?? []
        return sections.compactMap { section in
            let index = editable.firstIndex(of: section.id)
            guard section.isEnabled || index != nil else { return nil }
            return HomeSectionEntry(section: section, homeGroup: model.group(section, library: library), editableIndex: index)
        }
    }

    /// The selected configuration shows no section at all: none left, or every one hidden.
    private var hasNoSections: Bool {
        !sections.contains { $0.isEnabled && $0.isEditable }
    }

    // MARK: Body

    var body: some View {
        home(entries)
            .toolbar {
                HomeToolbar(isEditing: showsEditorBars, canEdit: pageStore.canEdit,
                            configurationName: pageStore.configurations.first { $0.id == pageStore.selectedConfiguration }?.name ?? "",
                            edit: { setEditing(true) }, done: { setEditing(false) }, addSection: { addsSection = true },
                            openConfigurations: { path.append(HomeRoute.configurations) },
                            refresh: { Task { await refresh() } }, actions: toolbarActions)
            }
            // The editor hides the tab bar while the home is being edited, and its add button
            // takes the bar's place.
            .hidesRootTabBar(showsEditorBars, hasBottomBar: true)
            .onChange(of: showsEditorBars, initial: true) { _, shown in onEditingChange(shown) }
            .navigationDestination(for: HomeRoute.self) { route in
                HomeRoutePage(route: route, library: library, openLayouts: { path.append($0) },
                              editConfiguration: { path.append(HomeRoute.configuration($0)) }, open: open, cardMenu: cardMenu)
                    .environment(\.homeCoverVersion, coverVersion)
            }
            .navigationDestination(for: HomeLayoutRoute.self) { route in
                HomeLayoutRoutePage(editor: route.editor, library: library)
                    .environment(\.homeCoverVersion, coverVersion)
            }
            .modifier(HomeCatalogActionStatus(actions: catalogActions))
            .onChange(of: catalogActions.reading) { _, reading in
                guard let reading else { return }
                catalogActions.reading = nil
                openCatalogBook(reading.book, reading.isTransient)
            }
            // A closed menu's items take no keyboard shortcut; the window's import keeps its own.
            .background {
                Button("Import books", action: toolbarActions.importBooks)
                    .keyboardShortcut("i", modifiers: .command)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
            .environment(\.homeCoverVersion, coverVersion)
            // Full screen: the gallery's previews run to the screen's edges.
            .fullScreenCover(isPresented: $addsSection) {
                HomeNewSectionSheet(library: library, added: { addedSection = $0; addsSection = false },
                                    close: { addsSection = false })
            }
    }

    private func home(_ entries: [HomeSectionEntry]) -> some View {
        let drawsNothing = entries.allSatisfy { !$0.isOnHome }
        return ScrollViewReader { proxy in
        ScrollView {
            // Each section has the gap after it (`HomeSectionSlot`), going with it where only the
            // home or only the editor gives it room.
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: 0).id(Self.top)
                if isEditing {
                    HomeEditorHeader(openConfigurations: { path.append(HomeRoute.configurations) })
                        .transition(.opacity)
                }
                VStack(alignment: .leading, spacing: 0) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        let editableCount = entries.count(where: { $0.editableIndex != nil })
                        ForEach(entries) { entry in
                            HomeSectionSlot(entry: entry, isEditing: isEditing, pageWidth: pageWidth, count: editableCount,
                                            openSettings: { path.append(HomeRoute.section($0)) }) { group in
                                HomeRowHost(group: group, model: model, identifiers: YueduHomeSectionIdentifiers(section: group.section, sections: sections),
                                            canEdit: pageStore.canEdit, open: open, openPlace: openPlace,
                                            openArticle: { path.append(HomeRoute.article($0.id)) }, cardMenu: cardMenu,
                                            openSettings: { path.append(HomeRoute.section(group.section.id)) })
                            }
                            .id(entry.id)
                        }
                    }
                    // Over a home with nothing drawn, the button is the empty state's own.
                    if pageStore.canEdit || isEditing, isEditing || !drawsNothing {
                        Button { setEditing(!isEditing) } label: { HomeEditButtonTitle(isEditing: isEditing) }
                            .buttonStyle(.bordered)
                            // One piece moving with the page through the morph.
                            .geometryGroup()
                            .frame(maxWidth: .infinity)
                            // Clear of the last section's ground, whose foot its row's room ends at.
                            .padding(.top, DSSpacing.xl)
                            .accessibilityLabel(HomeEditButtonTitle.text(isEditing: isEditing))
                            .accessibilityIdentifier("yueduHomeEdit")
                    }
                }
                .padding(.vertical, DSSpacing.lg)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
            .homeEditMorph(isEditing)
            .rootTabTitleScrollAnchor()
            // Both ways the home opens at its end, where Edit Home and Done are, travelling there
            // with the morph, until the reader scrolls it off its end.
            .pinsScrollToEnd(followsEnd, through: isEditing, bottomInset: bottomInset) { followsEnd = false }
            // A drag lets go at once, the morph's hold too.
            .onScrollDragBegan { followsEnd = false }
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.immediately)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrHomeView")
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .onChange(of: addedSection) { _, added in
            guard let added else { return }
            followsEnd = false
            withAnimation(reduceMotion ? nil : DSAnimation.standard) { proxy.scrollTo(added, anchor: .center) }
            addedSection = nil
        }
        // The editor edits one configuration; deleting it ends the edit. Another one picked on its
        // page is another page, opening at its top.
        .onChange(of: pageStore.selectedConfiguration) { _, _ in
            if isEditing {
                setEditing(false)
            } else {
                followsEnd = false
                proxy.scrollTo(Self.top, anchor: .top)
            }
        }
        }
        .overlay {
            if drawsNothing, !isEditing { emptyHome }
        }
        .refreshable { await refresh() }
        .animation(reduceMotion ? nil : DSAnimation.standard, value: entries.filter(\.isOnHome).map(\.id))
    }

    /// The home's own message, with its own buttons. An empty library is one reason for it, and
    /// keeps the identifier the empty library is known by.
    private var emptyHome: some View {
        ContentUnavailableView {
            Label(hasNoSections ? homeText("This home has no sections yet") : homeText("Nothing to explore yet"),
                  systemImage: "rectangle.stack")
        } actions: {
            if pageStore.canEdit {
                if hasNoSections {
                    Button(homeText("Add Section")) { addsSection = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("home.addSection")
                }
                Button(homeText("Edit Home")) { setEditing(true) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("home.edit")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isLibraryEmpty ? "emptyLibraryState" : "home.empty")
    }

    // MARK: Editing

    /// Pull to refresh, and the menu's Refresh.
    private func refresh() async {
        await refreshLibrary()
        await model.reload(sections)
    }

    /// The sections morph into their cards and back (`HomeSectionSlot`), the page taken to its end
    /// along the way. Reduce Motion switches at once.
    private func setEditing(_ editing: Bool) {
        // The bars change at the tap, outside the morph: changed in it, the page drew another
        // offset than the one it was set to.
        withAnimation(nil) { showsEditorBars = editing }
        withAnimation(reduceMotion ? nil : DSAnimation.homeEditMorph) {
            followsEnd = true
            isEditing = editing
        }
    }

    // MARK: Opening

    private func open(_ card: HomeCardContent) {
        if let book = card.shelfBook {
            openBook(book)
        } else if let page = card.catalogPage {
            path.append(page)
        }
    }

    private func openPlace(_ place: HomePlace) {
        switch place {
        case .page(let route): path.append(route)
        case .articles: openArticles()
        }
    }

    private func cardMenu(_ card: HomeCardContent) -> AnyView {
        if let book = card.shelfBook { return bookMenu(book) }
        return AnyView(Group {
            Button { begin(.read, card) } label: {
                Label(sourcesText("Start reading"), systemImage: "book")
            }
            Button { begin(.addToLibrary, card) } label: {
                Label("Save to Library", systemImage: "square.and.arrow.down")
            }
        })
    }

    private func begin(_ action: CatalogActionModel.Action, _ card: HomeCardContent) {
        catalogActions.begin(action, card: card, importer: bookImporter, persistence: persistenceActor)
    }
}

// MARK: - A section

/// One section with what its taps and its header's long press do.
private struct HomeRowHost: View {
    let group: HomeSectionGroup
    let model: HomeModel
    let identifiers: YueduHomeSectionIdentifiers
    let canEdit: Bool
    let open: (HomeCardContent) -> Void
    let openPlace: (HomePlace) -> Void
    let openArticle: (SubscriptionArticle) -> Void
    let cardMenu: (HomeCardContent) -> AnyView
    let openSettings: () -> Void
    @State private var confirmsDelete = false

    var body: some View {
        HomeRowView(group: group,
                    load: { await model.load(group.section) },
                    retry: { await model.retry(group.section) },
                    showAll: HomePlace.showAll(group.section).map { place in { openPlace(place) } },
                    open: { card, _ in open(card) },
                    openLocation: { location in
                        guard case .opdsFeed(let connectionID, _) = group.section.binding else { return }
                        openPlace(.page(.feed(HomeFeedRoute(catalogID: connectionID, address: location.id, title: location.title))))
                    },
                    openCollection: { list in
                        HomePlace.page(of: list.opening, parameters: list.parameters, title: list.title).map(openPlace)
                    },
                    openArticle: openArticle,
                    actions: actions,
                    contextActions: cardMenu,
                    cardIdentifierPrefix: identifiers.cardPrefix)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifiers.shelf)
            .accessibilityValue(yueduSourceLocalized(group.section.layout.style.titleKey))
            .homeSectionDeleteConfirmation(isPresented: $confirmsDelete, title: group.title) {
                HomePageStore.shared.edit { $0.removeSection(group.section.id) }
            }
    }

    private var actions: HomeSectionActions? {
        guard canEdit else { return nil }
        return HomeSectionActions(
            setLayout: { layout in
                withAnimation(DSAnimation.standard) {
                    HomePageStore.shared.edit { $0.setLayout(layout, section: group.section.id) }
                }
            },
            hide: { HomePageStore.shared.edit { $0.setEnabled(false, section: group.section.id) } },
            openSettings: openSettings,
            delete: { confirmsDelete = true })
    }
}

/// Keep the existing shelf/card contract on one eligible section per binding.
/// Additional editable sections use their persisted identity, without duplicate IDs.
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

/// Edit Home and Done crossfading on the button at the home's end, each centred on the capsule
/// as it narrows or widens to the new title.
private struct HomeEditButtonTitle: View {
    let isEditing: Bool

    static func text(isEditing: Bool) -> String {
        isEditing ? homeText("Done") : homeText("Edit Home")
    }

    var body: some View {
        // The title shown sizes the capsule; both are drawn over it. The button reads its own label.
        Text(Self.text(isEditing: isEditing))
            .hidden()
            .overlay {
                ZStack {
                    Text(Self.text(isEditing: false)).opacity(isEditing ? 0 : 1)
                    Text(Self.text(isEditing: true)).opacity(isEditing ? 1 : 0)
                }
                .fixedSize()
                .accessibilityHidden(true)
            }
    }
}
