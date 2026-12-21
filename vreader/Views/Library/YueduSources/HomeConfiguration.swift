// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Services/Works/HomeConfiguration.swift.
// Host changes: no custom pages to move in, no iCloud items and no language swap of the
// defaults. The default configuration's sections stay in the page the app always saved
// (`HomePageStore`), so this type is not written as one file.
import Foundation

/// Which configuration: the default one or one of the reader's own.
struct HomeConfigurationID: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }
    init(_ id: UUID) { rawValue = id.uuidString }

    static let defaults = Self(rawValue: "default")

    var isBuiltIn: Bool { self == .defaults }
}

/// One configuration other than the default: its name and sections.
struct HomeConfiguration: Codable, Hashable, Identifiable, Sendable {
    var id: HomeConfigurationID
    var name: String
    var sections: [HomeSection]
}

/// Where a new configuration starts: with no section, or with the app's defaults.
enum HomeConfigurationTemplate: String, Sendable {
    case blank
    case defaults = "default"
}

/// What the configurations page lists: a configuration's id and name.
struct HomeConfigurationListing: Identifiable, Hashable, Sendable {
    let id: HomeConfigurationID
    let name: String
}

struct HomeConfigurations: Hashable, Sendable {
    /// The default configuration's sections.
    var sections: [HomeSection]
    /// The reader's own, in the order the configurations page lists them.
    var configurations: [HomeConfiguration] = []
    /// Nil is the default.
    var selected: HomeConfigurationID?
    /// Where the default sits among the reader's own; nil is first.
    var defaultsIndex: Int?
    /// Whether the reader deleted the default; `sections` is then empty.
    var defaultsDeleted = false

    /// What is shown when the selected one goes: the default, else the first left.
    private var replacement: HomeConfigurationID? {
        defaultsDeleted ? listings.first?.id : nil
    }

    // MARK: Reading

    /// The selected configuration's id; one that is gone reads as the default, or once that is
    /// deleted, as the first.
    var selectedID: HomeConfigurationID {
        guard let selected, configurations.contains(where: { $0.id == selected }) else {
            return replacement ?? .defaults
        }
        return selected
    }

    func sections(of id: HomeConfigurationID) -> [HomeSection] {
        if id == .defaults { return sections }
        return configurations.first { $0.id == id }?.sections ?? []
    }

    /// The reader's own in their order, with the default where it was moved to unless deleted.
    var listings: [HomeConfigurationListing] {
        var listed = configurations.map { HomeConfigurationListing(id: $0.id, name: $0.name) }
        guard !defaultsDeleted else { return listed }
        listed.insert(HomeConfigurationListing(id: .defaults, name: homeText("Default")),
                      at: min(max(defaultsIndex ?? 0, 0), listed.count))
        return listed
    }

    // MARK: Changing

    mutating func setSections(_ newSections: [HomeSection], of id: HomeConfigurationID) {
        if id == .defaults {
            sections = newSections
        } else if let index = configurations.firstIndex(where: { $0.id == id }) {
            configurations[index].sections = newSections
        }
    }

    /// A new one, named as the reader typed it, a blank name becoming "Home" and a taken one
    /// numbered. It goes last and becomes the selected one.
    @discardableResult
    mutating func create(named name: String, sections newSections: [HomeSection],
                         makeID: () -> UUID = UUID.init) -> HomeConfigurationID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = HomeConfigurationID(makeID())
        configurations.append(HomeConfiguration(id: id, name: uniqueName(trimmed.isEmpty ? homeText("Home") : trimmed),
                                                sections: newSections))
        selected = id
        return id
    }

    /// A blank name, or a built-in, is left as it was.
    mutating func rename(_ id: HomeConfigurationID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !id.isBuiltIn, let index = configurations.firstIndex(where: { $0.id == id }) else { return }
        configurations[index].name = trimmed
    }

    /// The list in a new order, the default among the reader's own; `offsets` and `destination`
    /// count `listings`.
    mutating func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let listed = listings.map(\.id)
        let valid = offsets.filteredIndexSet { listed.indices.contains($0) }
        guard !valid.isEmpty, (0...listed.count).contains(destination) else { return }
        // `List`'s onMove: the destination is counted before the moved ones are taken out.
        var order = listed.indices.filter { !valid.contains($0) }.map { listed[$0] }
        order.insert(contentsOf: valid.map { listed[$0] }, at: destination - valid.count(in: 0..<destination))
        let own = Dictionary(configurations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        configurations = order.compactMap { own[$0] }
        defaultsIndex = order.firstIndex(of: .defaults).flatMap { $0 == 0 ? nil : $0 }
    }

    /// Any but the last one left. The one deleted, if selected, gives way to the default, else
    /// to the first left.
    mutating func delete(_ id: HomeConfigurationID) {
        let listed = listings
        guard listed.count > 1, let position = listed.firstIndex(where: { $0.id == id }) else { return }
        let wasSelected = selectedID == id
        if id == .defaults {
            defaultsDeleted = true
            sections = []
            defaultsIndex = nil
        } else {
            if let index = defaultsIndex, position < index { defaultsIndex = index - 1 == 0 ? nil : index - 1 }
            configurations.removeAll { $0.id == id }
        }
        if wasSelected { selected = replacement }
    }

    private func uniqueName(_ base: String) -> String {
        let taken = Set(configurations.map(\.name) + [homeText("Default")])
        guard taken.contains(base) else { return base }
        var number = 2
        while taken.contains("\(base) \(number)") { number += 1 }
        return "\(base) \(number)"
    }
}
