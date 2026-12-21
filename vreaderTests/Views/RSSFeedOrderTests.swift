import Foundation
import NookKit
@testable import NookReaderUI
import Testing

/// The order chosen in Yuedu's Organize sheet is a display preference beside the
/// library. It must never lose or repeat a feed.
@Suite("Yuedu feed order")
@MainActor
struct RSSFeedOrderTests {
    @Test func unplacedItemsKeepTheirOrderAfterPlacedOnes() {
        let result = RSSFeedOrder.arrange(["a", "b", "c", "d"], by: ["c", "gone", "a"], id: { $0 })
        #expect(result == ["c", "a", "b", "d"])
    }

    @Test func movesAreKeptAcrossLaunchesAndFolders() throws {
        let suite = "RSSFeedOrderTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = [feed("a"), feed("b"), feed("c")]
        let second = [feed("x"), feed("y")]

        let order = RSSFeedOrder(defaults: defaults)
        order.moveFeeds(first, fromOffsets: [2], toOffset: 0)
        order.moveFeeds(second, fromOffsets: [0], toOffset: 2)
        order.moveFolders(["News", "Torah"], fromOffsets: [1], toOffset: 0)
        order.renameFolder("Torah", to: "Shiurim")

        let reopened = RSSFeedOrder(defaults: defaults)
        #expect(reopened.ordered(feeds: first).map(\.id) == ["c", "a", "b"])
        #expect(reopened.ordered(feeds: second).map(\.id) == ["y", "x"])
        #expect(reopened.ordered(folders: ["News", "Shiurim"]) == ["Shiurim", "News"])
    }

    @Test func importAcceptsOnlyWebFeeds() throws {
        func entry(_ url: String, site: String? = nil) throws -> OPMLFeed {
            OPMLFeed(title: "t", feedURL: try #require(URL(string: url)), siteURL: site.flatMap(URL.init(string:)), category: nil)
        }
        #expect(OPMLImporter.isImportable(try entry("https://example.com/feed.xml", site: "https://example.com")))
        #expect(!OPMLImporter.isImportable(try entry("file:///etc/feed.xml")))
        #expect(!OPMLImporter.isImportable(try entry("https://user:secret@example.com/feed.xml")))
        #expect(!OPMLImporter.isImportable(try entry("https://example.com/feed.xml", site: "javascript:alert(1)")))
    }

    private func feed(_ id: String) -> Feed {
        let url = URL(string: "https://example.com/" + id)!
        return Feed(id: id, title: id, siteDescription: "", category: "", systemImage: "newspaper",
                    feedURL: url, siteURL: url, healthScore: 1)
    }
}
