// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Services/Works/HomePageStore.swift.
// Host changes: UserDefaults in place of explore_home.json; no sync, backup or default
// migrations of upstream's own history.
//
// What is stored, and why nothing saved before is lost:
// - `pageKey` holds the default configuration's sections exactly as the app has always saved
//   them. A home edited before configurations existed is simply the default configuration.
// - `extrasKey` is new and holds only what was not there before: the reader's other
//   configurations, their order and the selected one. A build older than it ignores the key,
//   keeps showing the default's sections, and never rewrites it.
// - Bindings a build does not know are kept as they came (`HomeSectionBinding.unknown`).
import Foundation
import OSLog

private let log = Logger(subsystem: "com.vreader.app", category: "HomePageStore")

/// Stores the home's sections and configurations, not books or catalog credentials.
@MainActor final class HomePageStore: ObservableObject {
    static let shared = HomePageStore(prunesPhotos: true)

    static let pageKey = "vreader.yuedu.home.sections.v1"
    static let extrasKey = "vreader.yuedu.home.configurations.v1"
    static let listContentKey = "vreader.yuedu.home.listContent.v1"

    @Published private(set) var home: HomeConfigurations
    /// False when a later build wrote the page, or it cannot be read: shown, never overwritten.
    @Published private(set) var canEdit = true
    let photos: HomeConfigurationPhotos
    let cardPhotos: HomeListCardPhotos
    private let defaults: UserDefaults

    private struct Extras: Codable {
        var schemaVersion = HomePage.currentSchemaVersion
        var configurations: [HomeConfiguration] = []
        var selected: HomeConfigurationID?
        var defaultsIndex: Int?
        var defaultsDeleted = false
    }

    init(defaults: UserDefaults = .standard, photosDirectory: URL? = nil, prunesPhotos: Bool = false) {
        self.defaults = defaults
        let folder = photosDirectory ?? URL.applicationSupportDirectory.appending(path: "YueduHome", directoryHint: .isDirectory)
        photos = HomeConfigurationPhotos(directory: folder.appending(path: "HomeConfigurationPhotos", directoryHint: .isDirectory),
                                         pixelSize: CGSize(width: 288, height: 288))
        // A banner card is about 400pt across on a phone, three pixels a point.
        cardPhotos = HomeListCardPhotos(directory: folder.appending(path: "HomeListCardPhotos", directoryHint: .isDirectory),
                                        pixelSize: CGSize(width: 1200, height: (1200 / DSLayout.homeBannerAspect).rounded()))
        home = HomeConfigurations(sections: Self.initialPage.sections)

        let saved = defaults.data(forKey: Self.pageKey)
        if let saved {
            if let page = try? JSONDecoder().decode(HomePage.self, from: saved) {
                home.sections = page.sections
                canEdit = page.schemaVersion <= HomePage.currentSchemaVersion
            } else {
                log.error("The saved home could not be read; it is left as it is")
                canEdit = false
            }
        }
        readExtras()
        if canEdit {
            if saved != nil { moveListContentOnce() }
            defaults.set(true, forKey: Self.listContentKey)
            if prunesPhotos { cardPhotos.removePhotos(keeping: HomeListCardPhotoID.all(in: home)) }
        }
    }

    static var initialPage: HomePage {
        HomePage(sections: [
            HomeSection(id: UUID(uuidString: "A11B0000-0000-4000-8000-000000000001")!, layout: HomeSectionLayout(style: .compactReadingCard), binding: .continueReading),
            HomeSection(id: UUID(uuidString: "A11B0000-0000-4000-8000-000000000002")!, layout: HomeSectionLayout(style: .row), binding: .latest)
        ])
    }

    /// The selected configuration's sections.
    var page: HomePage? { HomePage(sections: home.sections(of: home.selectedID)) }

    var configurations: [HomeConfigurationListing] { home.listings }
    var selectedConfiguration: HomeConfigurationID { home.selectedID }

    // MARK: Editing the selected configuration

    func edit(_ change: (inout HomePage) -> Void) {
        guard canEdit, var next = page else { return }
        change(&next)
        save(next)
    }

    func moveEditableSection(_ id: UUID, onto targetID: UUID) -> Bool {
        guard canEdit, var next = page, next.moveEditable(id, onto: targetID) else { return false }
        return save(next)
    }

    @discardableResult
    private func save(_ page: HomePage) -> Bool {
        change { $0.setSections(page.sections, of: $0.selectedID) }
    }

    // MARK: Configurations

    func select(_ id: HomeConfigurationID) {
        change { $0.selected = id == .defaults ? nil : id }
    }

    /// From a template: no section, or the sections the app starts with, whatever the reader's
    /// default has become. The new one is selected.
    func createConfiguration(named name: String, from template: HomeConfigurationTemplate) {
        let sections = switch template {
        case .blank: [HomeSection]()
        // New identities: the default configuration may still hold the originals.
        case .defaults: Self.initialPage.sections.map { HomeSection(layout: $0.layout, binding: $0.binding) }
        }
        change { $0.create(named: name, sections: sections) }
    }

    func renameConfiguration(_ id: HomeConfigurationID, to name: String) {
        change { $0.rename(id, to: name) }
    }

    /// Its photo goes with it; the last one left is kept.
    func deleteConfiguration(_ id: HomeConfigurationID) {
        guard canEdit, configurations.count > 1, configurations.contains(where: { $0.id == id }) else { return }
        change { $0.delete(id) }
        photos.removePhoto(for: id)
    }

    func moveConfigurations(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        change { $0.move(fromOffsets: offsets, toOffset: destination) }
    }

    // MARK: Reading and writing

    @discardableResult
    private func change(_ body: (inout HomeConfigurations) -> Void) -> Bool {
        guard canEdit else { return false }
        var next = home
        body(&next)
        guard next != home else { return true }
        do {
            let encoder = JSONEncoder()
            // Both encoded before either is written.
            let page = next.sections == home.sections ? nil : try encoder.encode(HomePage(sections: next.sections))
            let extras = Extras(configurations: next.configurations, selected: next.selected,
                                defaultsIndex: next.defaultsIndex, defaultsDeleted: next.defaultsDeleted)
            let isPlain = next.configurations.isEmpty && next.selected == nil && !next.defaultsDeleted
            let extrasData = isPlain && defaults.data(forKey: Self.extrasKey) == nil ? nil : try encoder.encode(extras)
            if let page { defaults.set(page, forKey: Self.pageKey) }
            if let extrasData { defaults.set(extrasData, forKey: Self.extrasKey) }
        } catch {
            log.error("The home could not be saved: \(error.localizedDescription, privacy: .public)")
            return false
        }
        home = next
        return true
    }

    private func readExtras() {
        guard let data = defaults.data(forKey: Self.extrasKey) else { return }
        do {
            let extras = try JSONDecoder().decode(Extras.self, from: data)
            if extras.schemaVersion > HomePage.currentSchemaVersion { canEdit = false }
            home.configurations = extras.configurations
            home.selected = extras.selected
            home.defaultsIndex = extras.defaultsIndex
            home.defaultsDeleted = extras.defaultsDeleted
        } catch {
            // Kept aside, so the next change does not write over it.
            defaults.set(data, forKey: Self.extrasKey + ".unreadable")
            log.error("The saved configurations could not be read: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Until now every section in a layout of lists drew the reader's collections, whatever it
    /// was bound to. Those sections are bound once to All Books, whose lists the collections
    /// are, so the same cards stay on the home.
    private func moveListContentOnce() {
        guard !defaults.bool(forKey: Self.listContentKey) else { return }
        change { home in
            for index in home.sections.indices
            where home.sections[index].drawsLists && [.continueReading, .latest].contains(home.sections[index].binding) {
                home.sections[index].binding = .bookshelf
            }
        }
    }
}
