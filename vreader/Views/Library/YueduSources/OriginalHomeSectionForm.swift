// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Explore/Home/HomeSectionForm.swift.
// Host changes: the preview reads the library the page holds; HebrewBooks' search words take the
// place of a module's parameters. Left out with their sources: a book source's categories and
// filters, and the libraries and categories of the newest books.
import SwiftUI

// MARK: - A section on the home

struct HomeSectionPage: View {
    let sectionID: UUID
    let library: HomeLibrary
    let openLayouts: (HomeLayoutRoute) -> Void
    @ObservedObject private var pageStore = HomePageStore.shared

    var body: some View {
        if let section = pageStore.page?.sections.first(where: { $0.id == sectionID }) {
            HomeSectionFormHost(section: section, library: library, openLayouts: openLayouts)
        } else {
            // Deleted, here or from its long press: the page empties as it pops.
            DSColor.groupedBackground.ignoresSafeArea()
        }
    }
}

/// Makes the form's editor once.
private struct HomeSectionFormHost: View {
    let library: HomeLibrary
    let openLayouts: (HomeLayoutRoute) -> Void
    @StateObject private var editor: HomeSectionEditor

    init(section: HomeSection, library: HomeLibrary, openLayouts: @escaping (HomeLayoutRoute) -> Void) {
        self.library = library
        self.openLayouts = openLayouts
        _editor = StateObject(wrappedValue: HomeSectionEditor(section: section))
    }

    var body: some View {
        HomeSectionForm(editor: editor, library: library, openLayouts: openLayouts)
    }
}

// MARK: - A new section

/// Full screen over the home: a layout, then the form. The home closes it.
struct HomeNewSectionSheet: View {
    let library: HomeLibrary
    /// The section Add put on the home.
    let added: (UUID) -> Void
    /// Cancel.
    let close: () -> Void
    /// Every page is pushed by value: see `HomeLayoutRoute`.
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            // Every layout, whatever the sources: a layout of lists draws any source's lists.
            HomeLayoutGallery(choices: HomeLayoutStyle.allCases, sample: HomeLayoutSample(library: library),
                              identifierPrefix: "homeNewSection.layout") { style in
                path.append(HomeNewSectionRoute(editor: HomeSectionEditor(layout: HomeSectionLayout(style: style))))
            }
            .navigationTitle(homeText("Add Section"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: close) {
                        Label(yueduSourceLocalized("取消"), systemImage: "xmark")
                    }
                    .accessibilityIdentifier("homeNewSection.cancel")
                }
            }
            .navigationDestination(for: HomeNewSectionRoute.self) { route in
                HomeSectionForm(editor: route.editor, library: library, openLayouts: { path.append($0) },
                                added: { added(route.editor.draft.id) })
            }
            .navigationDestination(for: HomeLayoutRoute.self) { HomeLayoutRoutePage(editor: $0.editor, library: library) }
        }
    }
}

/// The new section's form, on the sheet's own stack. It carries the editor: read from the sheet's
/// state, it was still nil when the page was built, and the page stayed empty.
private struct HomeNewSectionRoute: Hashable {
    let editor: HomeSectionEditor

    static func == (a: Self, b: Self) -> Bool { a.editor === b.editor }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(editor)) }
}

// MARK: - The form

/// A form's layouts, pushed on the path of the stack the form is on. Upstream pushes them with
/// `navigationDestination(isPresented:)`. Over a page that is on the stack's path, iOS 27 then
/// built the form again tens of thousands of times during the push, and the app froze for
/// seconds to minutes (iOS 27 iPhone simulator). From the path it is built a handful of times.
/// The stack's root registers it: with a link to a destination the form registered, a tap was
/// seen to open nothing.
struct HomeLayoutRoute: Hashable {
    let editor: HomeSectionEditor

    static func == (a: Self, b: Self) -> Bool { a.editor === b.editor }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(editor)) }
}

/// The page `HomeLayoutRoute` shows.
struct HomeLayoutRoutePage: View {
    @ObservedObject var editor: HomeSectionEditor
    let library: HomeLibrary

    var body: some View {
        HomeLayoutChoicePage(choices: editor.draft.binding.map(HomeLayoutStyle.choices(for:)) ?? HomeLayoutStyle.allCases,
                             current: editor.draft.layout, sample: HomeLayoutSample(library: library)) { style in
            editor.setLayout(HomeSectionLayout(style: style))
        }
        .hidesRootTabBar()
    }
}

/// What the content picker is opened for.
private enum HomeSectionPickerMode: Hashable, Identifiable {
    /// The section's one list.
    case choose
    /// Cards for a layout of lists.
    case addLists
    /// Another list in the place of a card of a layout of lists.
    case replaceCard(Int)

    var id: Self { self }
}

/// Delete, which leaves the page once the reader confirms. A leaf, so whatever it reads
/// invalidates only itself.
private struct HomeSectionDeleteButton: View {
    let title: String
    let delete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirms = false

    var body: some View {
        Button(yueduSourceLocalized("刪除"), role: .destructive) { confirms = true }
            .accessibilityIdentifier("homeSection.delete")
            .homeSectionDeleteConfirmation(isPresented: $confirms, title: title) {
                dismiss()
                delete()
            }
    }
}

struct HomeSectionForm: View {
    @ObservedObject var editor: HomeSectionEditor
    let library: HomeLibrary
    /// Puts the layouts on the stack's path.
    let openLayouts: (HomeLayoutRoute) -> Void
    /// Add put the section on the home.
    var added: () -> Void = {}

    /// The preview's own model: it loads one real page of the section as the home would, without
    /// touching the home's rows.
    @StateObject private var preview = HomeModel()
    @State private var presentedPicker: HomeSectionPickerMode?
    /// The card a layout of lists edits, by its place: the one picked in the preview.
    @State private var pickedCard = 0

    private var draft: HomeSectionEditor.Draft { editor.draft }

    /// What the section is called when the reader names it nothing.
    private var defaultTitle: String {
        guard let binding = draft.binding else { return homeText("Title") }
        return HomeSection(layout: draft.layout, binding: binding, parameters: draft.parameters).editorTitle()
    }

    private var title: String { draft.title.isEmpty ? defaultTitle : draft.title }

    /// The line under the name when the reader writes none: the binding's own, if it has one.
    private var defaultSubtitle: String {
        draft.binding.flatMap { HomeSection(layout: draft.layout, binding: $0).displaySubtitle } ?? homeText("Optional")
    }

    /// A layout of lists: the picked card's name, source and parameters in place of the section's.
    private var drawsLists: Bool { draft.layout.style.drawsLists }

    var body: some View {
        Form {
            if let section = editor.previewSection {
                // On the page's ground, not in a section's card: the section as the home draws it.
                Section {
                    previewContent(section)
                        .listRowInsets(EdgeInsets(top: DSSpacing.md, leading: 0, bottom: DSSpacing.md, trailing: 0))
                        .listRowBackground(Color.clear)
                } header: {
                    Text(homeText("Preview"))
                }
            } else if let addListCard {
                // A layout of lists with no list yet: its one card, Add list.
                Section {
                    addListOnly(addListCard)
                } header: {
                    Text(homeText("Preview"))
                }
            }
            Section {
                LabeledContent(homeText("Title")) {
                    TextField(homeText("Title"), text: Binding(get: { draft.title }, set: { editor.setTitle($0) }),
                              prompt: Text(defaultTitle))
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("homeSection.title")
                }
                LabeledContent(homeText("Subtitle")) {
                    TextField(homeText("Subtitle"), text: Binding(get: { draft.subtitle }, set: { editor.setSubtitle($0) }),
                              prompt: Text(defaultSubtitle))
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("homeSection.subtitle")
                }
                if drawsLists {
                    pickedCardNameRows
                } else {
                    layoutRow
                    valueRow(homeText("Source"), value: sourceDescription, identifier: "homeSection.source") { presentedPicker = .choose }
                }
            }
            .listRowBackground(DSColor.surface)
            if drawsLists {
                pickedCardSections
            } else if draft.binding == .hebrewBooks {
                HomeHebrewBooksParameters(query: draft.parameters[HomeSection.hebrewBooksQueryKey] ?? "") {
                    editor.setParameter(HomeSection.hebrewBooksQueryKey, to: $0)
                }
            }
            if !editor.isNew {
                Section {
                    Toggle(homeText("Show on Home"), isOn: Binding(get: { draft.isEnabled }, set: { editor.setEnabled($0) }))
                        .accessibilityIdentifier("homeSection.enabled")
                }
                .listRowBackground(DSColor.surface)
                Section {
                    HomeSectionDeleteButton(title: title) { editor.delete() }
                }
                .listRowBackground(DSColor.surface)
            }
        }
        .yueduSettingsSurface()
        .navigationTitle(editor.isNew ? homeText("Add Section") : title)
        .toolbarTitleDisplayMode(.inline)
        .accessibilityIdentifier("homeSection.form")
        .toolbar {
            if editor.isNew {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if editor.add() { added() }
                    } label: {
                        Label(homeText("Add"), systemImage: "checkmark")
                    }
                    .disabled(draft.binding == nil)
                    .accessibilityIdentifier("homeSection.add")
                }
            }
        }
        .sheet(item: $presentedPicker) { mode in
            NavigationStack { picker(mode) }
        }
    }

    // MARK: The picked card

    // A layout of lists edits one card at a time: the card picked in the preview, outlined there,
    // its name with the section's, then its source, parameters and Remove. The preview's last card
    // adds one through the content picker and picks it. A section keeps one card at least.

    /// The picked card's place, kept among the cards as they are removed.
    private var pickedIndex: Int { min(pickedCard, max(editor.listCards.count - 1, 0)) }

    private var pickedListCard: HomeListCard? {
        editor.listCards.indices.contains(pickedIndex) ? editor.listCards[pickedIndex] : nil
    }

    /// The preview's last card, while the section has room for one.
    private var addListCard: HomeAddListCard? {
        guard drawsLists, editor.canAddCard else { return nil }
        return HomeAddListCard { presentedPicker = .addLists }
    }

    /// The picked card's name, empty following its list, and a banner card's photo.
    @ViewBuilder
    private var pickedCardNameRows: some View {
        if let card = pickedListCard {
            let index = pickedIndex
            LabeledContent(homeText("Name")) {
                TextField(homeText("Name"), text: Binding(get: { card.title }, set: { editor.setCardTitle(at: index, to: $0) }),
                          prompt: Text(card.listName))
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("homeSection.listCard.name")
            }
            if draft.layout.style == .bannerCards, let photoID = editor.photoID(of: card) {
                HomeListCardPhotoRow(photos: editor.cardPhotos, id: photoID)
            }
        }
    }

    @ViewBuilder
    private var pickedCardSections: some View {
        if let card = pickedListCard {
            let index = pickedIndex
            Section {
                valueRow(homeText("Source"), value: description(of: card), identifier: "homeSection.listCard.source") {
                    presentedPicker = .replaceCard(index)
                }
                layoutRow
            } header: {
                Text(homeText("Source"))
            }
            .listRowBackground(DSColor.surface)
            if card.binding == .hebrewBooks {
                HomeHebrewBooksParameters(query: card.parameters[HomeSection.hebrewBooksQueryKey] ?? "") {
                    editor.setCardParameter(at: index, HomeSection.hebrewBooksQueryKey, to: $0)
                }
            }
            Section {
                Button(homeText("Remove"), role: .destructive) {
                    editor.removeCard(at: index)
                    pickedCard = max(index - 1, 0)
                }
                .disabled(editor.listCards.count < 2)
                .accessibilityValue(card.name)
                .accessibilityIdentifier("homeSection.listCard.remove")
            }
            .listRowBackground(DSColor.surface)
        }
    }

    // MARK: Rows

    /// "Source › list", as the section's own source reads.
    private func description(of card: HomeListCard) -> String {
        let source = card.binding.contentOwner?.name ?? ""
        let list = card.listName
        return [source, list == source ? "" : list].filter { !$0.isEmpty }.joined(separator: " › ")
    }

    /// Not set before the content picker.
    private var sourceDescription: String {
        guard let binding = draft.binding, binding.contentOwner != nil else { return homeText("Not Set") }
        return description(of: HomeListCard(binding: binding, parameters: draft.parameters, title: binding.namesItsList ? "" : draft.title))
    }

    private var layoutRow: some View {
        valueRow(yueduSourceLocalized("呈現方式"), value: yueduSourceLocalized(draft.layout.style.titleKey),
                 identifier: "homeSection.layout") { openLayouts(HomeLayoutRoute(editor: editor)) }
    }

    private func valueRow(_ title: String, value: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            LabeledContent(title) {
                HStack(spacing: DSSpacing.xs) {
                    Text(value)
                        .foregroundStyle(DSColor.textSecondary)
                        .multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.forward")
                        .font(DSFont.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.textTertiary)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(DSColor.textPrimary)
        }
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func picker(_ mode: HomeSectionPickerMode) -> some View {
        switch mode {
        case .choose:
            HomeContentSourcePicker(current: draft.binding, collections: library.collections.map(\.name)) { choice in
                editor.choose(choice.binding, parameters: choice.parameters, itemTitle: choice.itemTitle)
                presentedPicker = nil
            } cancel: {
                presentedPicker = nil
            }
        case .addLists:
            HomeContentSourcePicker(current: nil, collections: library.collections.map(\.name),
                                    title: yueduSourceLocalized("加入清單")) { choice in
                add([choice])
            } chooseAll: { choices in
                add(choices)
            } cancel: {
                presentedPicker = nil
            }
        case .replaceCard(let index):
            if editor.listCards.indices.contains(index) {
                HomeContentSourcePicker(current: editor.listCards[index].binding, collections: library.collections.map(\.name)) { choice in
                    editor.replaceCard(at: index, with: choice.card)
                    presentedPicker = nil
                } cancel: {
                    presentedPicker = nil
                }
            }
        }
    }

    /// The card added is the one the form then edits.
    private func add(_ choices: [HomeContentChoice]) {
        if let index = editor.addCards(choices.map(\.card)) { pickedCard = index }
        presentedPicker = nil
    }

    // MARK: Preview

    @ViewBuilder
    private func previewContent(_ section: HomeSection) -> some View {
        let group = preview.group(section, library: library, keepsEveryCard: drawsLists)
        if drawsLists, editor.listCards.isEmpty, let addListCard {
            addListOnly(addListCard)
        } else if drawsLists || !group.isSettledEmpty {
            HomeRowView(group: group,
                        load: { await preview.load(section) },
                        retry: { await preview.retry(section) },
                        open: { _, _ in }, openLocation: { _ in }, openCollection: { pickedCard = $0.cardIndex })
                .environment(\.homeSelectedCollections, Set(group.content.collections.filter { $0.cardIndex == pickedIndex }.map(\.id)))
                .environment(\.homeAddListCard, addListCard)
        } else {
            Text(homeText("There is nothing here"))
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textSecondary)
                .frame(maxWidth: .infinity)
        }
    }

    /// The preview of a layout of lists with no card yet: the same tile its row ends with, alone.
    private func addListOnly(_ action: HomeAddListCard) -> some View {
        HomeAddListTile(action: action)
            .frame(height: DSLayout.homeCategoryCardHeight)
            .padding(.horizontal, DSSpacing.lg)
            .listRowInsets(EdgeInsets(top: DSSpacing.md, leading: 0, bottom: DSSpacing.md, trailing: 0))
            .listRowBackground(Color.clear)
    }
}

/// A banner card's photo for the picked card: add one, or change or remove it.
private struct HomeListCardPhotoRow: View {
    @ObservedObject var photos: HomeListCardPhotos
    let id: HomeListCardPhotoID

    var body: some View {
        HomePhotoPicker(photos: photos, id: id) {
            Text(photos.images[id] == nil ? homeText("Add Photo") : homeText("Change Photo"))
                .font(DSFont.body)
        }
        .accessibilityIdentifier("homeSection.listCard.photo")
    }
}

/// HebrewBooks' one parameter, in upstream's filter section: words its catalog is searched for.
private struct HomeHebrewBooksParameters: View {
    let query: String
    let set: (String?) -> Void

    var body: some View {
        Section {
            TextField(homeText("Search words"), text: Binding(get: { query }, set: { set($0.isEmpty ? nil : $0) }))
                .submitLabel(.done)
                .accessibilityIdentifier("homeSection.parameter.query")
        } header: {
            Text(homeText("Filter"))
        } footer: {
            Text(homeText("Only books whose title, author or topic has these words. Empty shows them all."))
                .yueduSettingsFooter()
        }
        .listRowBackground(DSColor.surface)
    }
}
