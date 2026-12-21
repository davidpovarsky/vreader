// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: Modules/Features/BookSource/
// BookSourceManagementModel.swift and BookSourceRowViews.swift (row groups and what a row's group
// commands act on), BookSourceGroupExpansionStore.swift, and Modules/Features/Library/
// LibraryEntries.swift (LibrarySourceGroups). Storage is the host's SwiftData BookSource, with no
// new fields: a source's groups are its sourceGroup, and its place in the list its customOrder.

import Combine
import Foundation
import SwiftData

/// A source's groups. Legado writes them in one field, separated by commas.
enum BookSourceGroups {
    /// Shown for sources with no group; never stored.
    static let defaultID = "yuedu.default-group"
    static var defaultName: String { sourcesText("Ungrouped") }

    struct Count: Identifiable, Hashable {
        let name: String
        let count: Int
        var id: String { name }
    }

    static func names(in field: String?) -> [String] {
        var seen = Set<String>()
        return (field ?? "")
            .components(separatedBy: CharacterSet(charactersIn: ",;，；"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Every group the sources name, in name order. A source in two groups counts in both.
    @MainActor
    static func counts(of sources: [BookSource], excluding excluded: Set<String> = []) -> [Count] {
        var counts: [String: Int] = [:]
        for source in sources {
            for name in names(in: source.sourceGroup) where !excluded.contains(name) {
                counts[name, default: 0] += 1
            }
        }
        return counts.map { Count(name: $0.key, count: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The field after leaving `old` and joining `new`, keeping the other groups in place. An
    /// empty `old` leaves nothing, an empty `new` joins nothing.
    static func replacing(_ old: String, with new: String, in field: String?) -> String? {
        var names = names(in: field)
        let joined = new.trimmingCharacters(in: .whitespacesAndNewlines)
        let index = names.firstIndex(of: old)
        if let index { names.remove(at: index) }
        if !joined.isEmpty, !names.contains(joined) {
            names.insert(joined, at: index ?? names.count)
        }
        return names.isEmpty ? nil : names.joined(separator: ",")
    }
}

/// One group of the management list, or the sources with none.
struct BookSourceRowGroup: Identifiable {
    let id: String
    let name: String
    let sources: [BookSource]

    /// The stored name; empty for the sources with no group.
    var storedName: String { id == BookSourceGroups.defaultID ? "" : name }

    /// The groups in name order, then the sources with none.
    @MainActor
    static func groups(of sources: [BookSource]) -> [BookSourceRowGroup] {
        var members: [String: [BookSource]] = [:]
        var ungrouped: [BookSource] = []
        for source in sources {
            let names = BookSourceGroups.names(in: source.sourceGroup)
            if names.isEmpty { ungrouped.append(source) }
            for name in names { members[name, default: []].append(source) }
        }
        var groups = members.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { BookSourceRowGroup(id: "group." + $0, name: $0, sources: members[$0] ?? []) }
        if !ungrouped.isEmpty {
            groups.append(BookSourceRowGroup(id: BookSourceGroups.defaultID, name: BookSourceGroups.defaultName,
                                             sources: ungrouped))
        }
        return groups
    }
}

/// What a row's group commands act on. A source can be in several groups, so they change one and
/// keep the rest.
enum BookSourceRowGroupScope: Equatable {
    /// Moving swaps this group for the picked one. Empty: nothing to leave, so moving only joins.
    case leaving(String)
    /// Listed under none of its several groups, in the flat list or a search: picking joins one,
    /// and each can be left by name.
    case several([String])
}

/// Local presentation preferences. Only collapsed groups are stored, so new groups start expanded.
@MainActor
final class BookSourceGroupExpansionStore: ObservableObject {
    private static let storageKey = "vreader.yuedu.bookSources.collapsedGroups"
    private let defaults: UserDefaults
    @Published private var collapsedGroups: Set<String>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        collapsedGroups = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
    }

    func isExpanded(_ id: String) -> Bool { !collapsedGroups.contains(id) }

    func toggle(_ id: String) {
        if collapsedGroups.remove(id) == nil { collapsedGroups.insert(id) }
        defaults.set(collapsedGroups.sorted(), forKey: Self.storageKey)
    }
}

/// Every change the book source pages make. Each runs in a context of its own, so a failed one
/// leaves the host's context and its unrelated edits alone.
@MainActor
struct BookSourceManager {
    let context: ModelContext

    private func change(_ sources: [BookSource], _ edit: (BookSource, ModelContext) -> Void) throws {
        let transaction = ModelContext(context.container)
        for source in sources {
            if let stored = transaction.model(for: source.persistentModelID) as? BookSource {
                edit(stored, transaction)
            }
        }
        try transaction.save()
    }

    /// Nil once saved, else what to tell the reader.
    func save(_ draft: YueduBookSourceDraft, editing existing: BookSource?) -> String? {
        let url = draft.trimmedURL
        let transaction = ModelContext(context.container)
        do {
            let holders = try transaction.fetch(FetchDescriptor<BookSource>(predicate: #Predicate { $0.sourceURL == url }))
            if holders.contains(where: { $0.persistentModelID != existing?.persistentModelID }) {
                return String(localized: "This source URL is already in use.")
            }
            let target: BookSource
            if let existing {
                guard let stored = transaction.model(for: existing.persistentModelID) as? BookSource else {
                    return String(localized: "Could not save changes.")
                }
                target = stored
            } else {
                target = BookSource(sourceURL: url, sourceName: draft.sourceName)
                transaction.insert(target)
            }
            draft.apply(to: target)
            try transaction.save()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func setEnabled(_ enabled: Bool, for sources: [BookSource]) throws {
        // In the host's context, so a switch answers at once; put back if it cannot be saved.
        let changed = sources.filter { $0.enabled != enabled }
        for source in changed { source.enabled = enabled }
        do {
            try context.save()
        } catch {
            for source in changed { source.enabled = !enabled }
            throw error
        }
    }

    func delete(_ sources: [BookSource]) throws {
        try change(sources) { stored, transaction in transaction.delete(stored) }
    }

    func replaceGroup(_ old: String, with new: String, for sources: [BookSource]) throws {
        try change(sources) { stored, _ in
            stored.sourceGroup = BookSourceGroups.replacing(old, with: new, in: stored.sourceGroup)
        }
    }

    /// Gives every source one group, its site's name, and returns how many changed.
    func groupByDomain(_ sources: [BookSource]) throws -> Int {
        let grouped = sources.filter { source in
            guard let domain = Self.domain(of: source.sourceURL) else { return false }
            return source.sourceGroup != domain
        }
        try change(grouped) { stored, _ in stored.sourceGroup = Self.domain(of: stored.sourceURL) }
        return grouped.count
    }

    static func domain(of address: String) -> String? {
        guard let host = URLComponents(string: address)?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Ahead of, or after, every other source.
    func move(_ source: BookSource, toTop: Bool, among sources: [BookSource]) throws {
        let orders = sources.map(\.customOrder)
        let place = toTop ? (orders.min() ?? 0) - 1 : (orders.max() ?? 0) + 1
        try change([source]) { stored, _ in stored.customOrder = place }
    }

    /// Writes the sources, replacing any with the same address, and returns how many.
    func add(_ imported: [BookSource]) throws -> Int {
        let transaction = ModelContext(context.container)
        for source in imported { transaction.insert(source) }
        try transaction.save()
        return imported.count
    }

    /// A Legado JSON file named for what it holds, in a folder of its own.
    static func exportFile(of sources: [BookSource], named name: String) throws -> URL {
        let data = try LegadoImporter.exportSources(sources)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let plain = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters))
            .joined(separator: "-").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let file = folder.appendingPathComponent(plain.isEmpty ? "sources" : String(plain.prefix(80)))
            .appendingPathExtension("json")
        try data.write(to: file, options: .atomic)
        return file
    }

    static func exportText(of sources: [BookSource]) throws -> String {
        String(decoding: try LegadoImporter.exportSources(sources), as: UTF8.self)
    }
}
