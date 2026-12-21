import Foundation
import NookKit
import Observation
import SwiftUI

/// Host adapter: the order chosen in Yuedu's 整理訂閱 (Organize Feeds) sheet.
///
/// ReaderStore lists feeds and folders by name and has no order of its own. The order is
/// a display preference of this device, so it lives in defaults: nothing in the library,
/// its sync documents or its schema changes, and losing it only brings back the order by name.
@MainActor @Observable
final class RSSFeedOrder {
    static let shared = RSSFeedOrder()
    static let folderKey = "asufa.yuedu.rss.folderOrder"
    static let feedKey = "asufa.yuedu.rss.feedOrder"

    private var folderOrder: [String]
    private var feedOrder: [Feed.ID]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        folderOrder = defaults.stringArray(forKey: Self.folderKey) ?? []
        feedOrder = defaults.stringArray(forKey: Self.feedKey) ?? []
    }

    /// Items the reader placed come first, in that order; the rest keep the order given.
    func ordered(folders: [String]) -> [String] {
        Self.arrange(folders, by: folderOrder, id: { $0 })
    }

    func ordered(feeds: [Feed]) -> [Feed] {
        Self.arrange(feeds, by: feedOrder, id: { $0.id })
    }

    func moveFolders(_ folders: [String], fromOffsets offsets: IndexSet, toOffset destination: Int) {
        folderOrder = Self.moving(folders, offsets, destination)
        defaults.set(folderOrder, forKey: Self.folderKey)
    }

    /// `feeds` is one folder's list. Other folders keep their places.
    func moveFeeds(_ feeds: [Feed], fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let moved = Self.moving(feeds.map(\.id), offsets, destination)
        let ids = Set(moved)
        feedOrder = feedOrder.filter { !ids.contains($0) } + moved
        defaults.set(feedOrder, forKey: Self.feedKey)
    }

    func renameFolder(_ old: String, to new: String) {
        guard let index = folderOrder.firstIndex(of: old) else { return }
        folderOrder[index] = new
        defaults.set(folderOrder, forKey: Self.folderKey)
    }

    static func arrange<Item>(_ items: [Item], by order: [String], id: (Item) -> String) -> [Item] {
        let places = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return items.enumerated().sorted { a, b in
            let left = places[id(a.element)] ?? Int.max
            let right = places[id(b.element)] ?? Int.max
            return left == right ? a.offset < b.offset : left < right
        }.map(\.element)
    }

    /// `Array.move(fromOffsets:toOffset:)` for a copy.
    static func moving<Item>(_ items: [Item], _ offsets: IndexSet, _ destination: Int) -> [Item] {
        var result = items
        result.move(fromOffsets: offsets, toOffset: destination)
        return result
    }
}

extension ReaderStore {
    /// Folders and feeds in the order the Yuedu screens show them.
    var rssFolders: [String] { RSSFeedOrder.shared.ordered(folders: feedFolders) }
    func rssSources(in folder: String) -> [Feed] { RSSFeedOrder.shared.ordered(feeds: feeds(inFolder: folder)) }
    var rssRootSources: [Feed] { RSSFeedOrder.shared.ordered(feeds: ungroupedFeeds) }
}
