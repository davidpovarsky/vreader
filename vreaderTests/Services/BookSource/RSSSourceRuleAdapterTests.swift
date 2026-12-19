import Foundation
import SwiftData
import Testing
@testable import vreader

@MainActor
@Suite("RSS explicit book-source rules")
struct RSSSourceRuleAdapterTests {
    private typealias Adapter = RSSSourceRuleAdapter

    @Test func explicitFeedOnlyAndSafeArticleHTML() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let container = try ModelContainer(for: BookSource.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let source = BookSource(sourceURL: "https://books.example", sourceName: "Example",
                                header: #"{"Authorization":"private"}"#)
        source.updateContentRule(BSContentRule(content: ".content p", nextContentUrl: "a@href"))
        context.insert(source)
        try context.save()
        let feed = "https://site.example/feed"
        let url = try #require(URL(string: "https://site.example/story"))
        let fetch: HTMLFetchProvider = { requested, headers in
            #expect(requested == url)
            #expect(headers == nil)
            return """
            <article class="content"><p>שלום &amp; welcome</p><p>&lt;script&gt;</p></article>
            <a href="/another">Next</a>
            """
        }
        let forbidden: HTMLFetchProvider = { _, _ in
            Issue.record("Unexpected request before matching the assigned source")
            throw URLError(.badURL)
        }
        func expectFailure(_ failure: Adapter.Failure, for id: String, at link: URL) async {
            do {
                _ = try await Adapter.extract(feedID: id, url: link, context: context,
                                              defaults: defaults, fetch: forbidden)
                Issue.record("Unexpected rule success")
            } catch {
                #expect(error as? Adapter.Failure == failure)
            }
        }
        await expectFailure(.noAssignment, for: feed, at: url)
        defaults.set(try JSONEncoder().encode(source.persistentModelID), forKey: Adapter.key(feed))
        await expectFailure(.noAssignment, for: feed + "/other", at: url)
        await expectFailure(.invalidArticle, for: feed, at: URL(fileURLWithPath: "/tmp/example"))
        let result = try await Adapter.extract(feedID: feed, url: url, context: ModelContext(container),
                                               defaults: defaults, fetch: fetch)
        #expect(result.contains("שלום"))
        #expect(result.contains("&amp;"))
        #expect(!result.contains("<script>"))
        #expect(result.hasPrefix("<p dir=\"auto\">"))
        do {
            _ = try await Adapter.extract(feedID: feed, url: url, context: context,
                                          defaults: defaults) { _, _ in "<div>No match</div>" }
            Issue.record("Empty extraction must fail")
        } catch {
            #expect(error as? PipelineError == .emptyContent)
        }
        do {
            _ = try await Adapter.extract(feedID: feed, url: url, context: context,
                                          defaults: defaults) { _, _ in throw URLError(.notConnectedToInternet) }
            Issue.record("Offline extraction must fail")
        } catch {
            #expect((error as? URLError)?.code == .notConnectedToInternet)
        }
        source.enabled = false
        await expectFailure(.unavailableSource, for: feed, at: url)
        context.delete(source)
        try context.save()
        await expectFailure(.unavailableSource, for: feed, at: url)
    }
}
