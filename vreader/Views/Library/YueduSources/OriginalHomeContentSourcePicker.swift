// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Explore/Home/HomeContentSourcePicker.swift.
// Host changes: the groups are the app's sources: its own lists, the reader's collections,
// HebrewBooks and the saved OPDS catalogs. Book sources and modules are not offered: the app has
// no list of theirs to show.
import SwiftUI

/// What the content picker gives the form.
struct HomeContentChoice: Equatable {
    let binding: HomeSectionBinding
    var parameters: [String: String] = [:]
    /// The item's name, for a binding that cannot name itself.
    var itemTitle: String = ""

    var card: HomeListCard { .picked(binding, parameters: parameters, name: itemTitle) }
}

struct HomeContentSourcePicker: View {
    let current: HomeSectionBinding?
    let collections: [String]
    /// The page's title: the name of the row or button that opened it.
    var title = homeText("Choose Content")
    let choose: (HomeContentChoice) -> Void
    /// Every list of a source at once, for a layout of lists: nil offers none.
    var chooseAll: (([HomeContentChoice]) -> Void)?
    let cancel: () -> Void

    @State private var catalogs: [OPDSSavedCatalog] = []

    private var owner: HomeContentOwner? { current?.contentOwner }

    var body: some View {
        List {
            Section {
                ForEach(HomeSectionBinding.appData, id: \.self) { row($0) }
            } header: {
                Text(HomeContentOwner.appData.name)
            }
            .listRowBackground(DSColor.surface)

            if !collections.isEmpty {
                HomeAllListsRow(choices: collections.map { HomeContentChoice(binding: .collection(name: $0)) }, chooseAll: chooseAll)
                Section {
                    ForEach(collections, id: \.self) { row(.collection(name: $0)) }
                } header: {
                    Text(HomeContentOwner.collections.name)
                }
                .listRowBackground(DSColor.surface)
            }

            Section {
                row(.hebrewBooks)
                ForEach(catalogs) { catalog in
                    NavigationLink {
                        HomeFeedChoices(catalog: catalog, current: current, choose: choose, chooseAll: chooseAll)
                    } label: {
                        LabeledContent {
                            if owner == .catalog(id: catalog.id.uuidString) { Text(homeText("Current")) }
                        } label: {
                            Label(catalog.name, systemImage: "server.rack")
                        }
                    }
                    .accessibilityIdentifier("homePicker.catalog.\(catalog.id.uuidString)")
                }
            } header: {
                Text(homeText("Libraries"))
            }
            .listRowBackground(DSColor.surface)
        }
        .yueduSettingsSurface()
        .navigationTitle(title)
        .toolbarTitleDisplayMode(.inline)
        .task { catalogs = HomeCatalogStore.loadCatalogs() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: cancel) {
                    Label(yueduSourceLocalized("取消"), systemImage: "xmark")
                }
                .accessibilityIdentifier("homePicker.cancel")
            }
        }
    }

    private func row(_ binding: HomeSectionBinding) -> some View {
        HomeChoiceRow(title: HomeSection(layout: .row, binding: binding).editorTitle(), isCurrent: current == binding) {
            choose(HomeContentChoice(binding: binding))
        }
    }
}

// MARK: - Rows

/// An item: its name, checked when it is the one in use.
private struct HomeChoiceRow: View {
    let title: String
    let isCurrent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .foregroundStyle(DSColor.textPrimary)
                Spacer()
                if isCurrent {
                    Image(systemName: "checkmark")
                        .foregroundStyle(DSColor.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("homePicker.item.\(title)")
    }
}

/// Every list the page offers, a card each. Nothing when it offers none, or for one list alone.
private struct HomeAllListsRow: View {
    let choices: [HomeContentChoice]
    let chooseAll: (([HomeContentChoice]) -> Void)?

    var body: some View {
        if let chooseAll, !choices.isEmpty {
            Section {
                Button { chooseAll(choices) } label: {
                    Text(homeText("All Lists"))
                        .foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("homePicker.allLists")
            } footer: {
                Text(homeText("A card for each list, up to \(HomeSection.listCardLimit)."))
                    .yueduSettingsFooter()
            }
            .listRowBackground(DSColor.surface)
        }
    }
}

// MARK: - A catalog

/// A saved OPDS catalog: itself, then the feeds it lists, fetched when this opens.
private struct HomeFeedChoices: View {
    private enum LoadState {
        case loading
        case loaded([CollectionLocation])
        case failed(String)
    }

    let catalog: OPDSSavedCatalog
    let current: HomeSectionBinding?
    let choose: (HomeContentChoice) -> Void
    let chooseAll: (([HomeContentChoice]) -> Void)?
    @State private var state = LoadState.loading

    private func choice(_ address: String, title: String) -> HomeContentChoice {
        HomeContentChoice(binding: .opdsFeed(connectionID: catalog.id.uuidString, url: address), itemTitle: title)
    }

    private var feeds: [CollectionLocation] {
        if case .loaded(let feeds) = state { feeds } else { [] }
    }

    var body: some View {
        List {
            HomeAllListsRow(choices: feeds.map { choice($0.id, title: $0.title) }, chooseAll: chooseAll)
            Section {
                row(choice(catalog.url, title: catalog.name))
                switch state {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity)
                case .loaded(let feeds):
                    ForEach(feeds, id: \.self) { row(choice($0.id, title: $0.title)) }
                case .failed(let message):
                    VStack(alignment: .leading, spacing: DSSpacing.sm) {
                        Text(message)
                            .font(DSFont.footnote)
                            .foregroundStyle(DSColor.textSecondary)
                        Button(homeText("Try Again")) { Task { await load() } }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .listRowBackground(DSColor.surface)
        }
        .yueduSettingsSurface()
        .navigationTitle(catalog.name)
        .toolbarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func row(_ choice: HomeContentChoice) -> some View {
        HomeChoiceRow(title: choice.itemTitle, isCurrent: current == choice.binding) { choose(choice) }
    }

    /// The catalog's navigation feeds. A catalog of books alone has none: it is the one feed.
    private func load() async {
        guard let url = URL(string: catalog.url) else {
            state = .failed(homeText("There is nothing here"))
            return
        }
        state = .loading
        do {
            let feed = try await OPDSClient().fetchFeed(url: url, credentials: HomeCatalogStore.credentials(for: catalog))
            state = .loaded(HomeModel.content(of: feed, catalogID: catalog.id).locations)
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed(error.localizedDescription)
        }
    }
}
