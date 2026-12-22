import Foundation
import Testing
@testable import vreader

@Suite("Searching every book source together")
@MainActor
struct BookSourceSearchRunTests {
    nonisolated private static func source(_ name: String) -> BookSourceSnapshot {
        BookSourceSnapshot(sourceURL: "https://\(name).test", sourceName: name, searchURL: "/s?q={{key}}",
                           ruleSearch: BSSearchRule(bookList: "li", name: "a", bookUrl: "a@href"))
    }

    nonisolated private static func book(_ name: String, _ author: String? = nil, _ url: String? = nil) -> BookSearchResult {
        BookSearchResult(name: name, author: author, bookUrl: url ?? "/b/" + name, coverUrl: nil)
    }

    /// Who was asked, and how many at once at most.
    private actor Log {
        var asked: [String] = []
        var now = 0
        var most = 0
        func begin(_ name: String) { asked.append(name); now += 1; most = max(most, now) }
        func end() { now -= 1 }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func aFailingOrSlowSourceHoldsUpNoOther() async {
        let run = BookSourceSearchRun(concurrency: 4, timeout: .milliseconds(150)) { source, _ in
            switch source.sourceName {
            case "broken": throw URLError(.cannotFindHost)
            case "slow": try await Task.sleep(for: .seconds(30)); return []
            default: return [Self.book("Dune", "Herbert")]
            }
        }
        run.start("dune", sources: ["a", "broken", "slow", "b"].map(Self.source))
        await waitUntil { run.results.rows.first?.origins.count == 2 }
        #expect(run.results.rows.count == 1)
        #expect(run.isInProgress, "The slow one is still being asked")
        await waitUntil { !run.isInProgress }
        #expect(run.completed == 4)
        #expect(run.failed == 1)
        #expect(run.timedOut == 1)
        #expect(run.problems.map(\.name).sorted() == ["broken", "slow"])
    }

    @Test func aWorkFromSeveralSourcesIsOneRowAndRepeatsAreDropped() async {
        let run = BookSourceSearchRun { source, _ in
            switch source.sourceName {
            case "a": [Self.book("三體", "刘慈欣"), Self.book("三體", "刘慈欣"), Self.book("Cooking", "X")]
            case "b": [Self.book("三体", "刘慈欣著"), Self.book("三体 II", "刘慈欣")]
            default: [Self.book("三体", nil)]
            }
        }
        run.start("三体", sources: ["a", "b", "c"].map(Self.source))
        await waitUntil { !run.isInProgress }
        let rows = run.results.rows
        #expect(rows.count == 3, "The work, the work without an author, and its sequel")
        #expect(rows[0].origins.map(\.source.sourceName).sorted() == ["a", "b"], "Most sources first among exact titles")
        #expect(rows[1].author.isEmpty)
        #expect(rows[2].name == "三体 II")
        #expect(!rows.contains { $0.name == "Cooking" }, "Unrelated to the words")
    }

    @Test func noMoreAreAskedAtOnceThanTheCap() async {
        let log = Log()
        let run = BookSourceSearchRun(concurrency: 3) { source, _ in
            await log.begin(source.sourceName)
            try await Task.sleep(for: .milliseconds(20))
            await log.end()
            return []
        }
        run.start("x", sources: (0..<10).map { Self.source("s\($0)") })
        await waitUntil { !run.isInProgress }
        #expect(await log.most == 3)
        #expect(await log.asked.count == 10)
        #expect(run.completed == 10)
    }

    @Test func pauseAsksTheRestOnResumeAndStopAsksNoMore() async {
        let log = Log()
        let run = BookSourceSearchRun(concurrency: 2) { source, _ in
            await log.begin(source.sourceName)
            try await Task.sleep(for: .milliseconds(60))
            return [Self.book("Dune " + source.sourceName)]
        }
        run.start("dune", sources: (0..<4).map { Self.source("s\($0)") })
        run.pause()
        #expect(run.isPaused)
        try? await Task.sleep(for: .milliseconds(150))
        #expect(run.completed == 0, "Cancelled while paused")
        run.resume()
        await waitUntil { !run.isInProgress }
        #expect(run.completed == 4)
        #expect(run.results.rows.count == 4)

        run.start("dune", sources: (0..<4).map { Self.source("t\($0)") })
        run.stop()
        try? await Task.sleep(for: .milliseconds(150))
        #expect(!run.isInProgress)
        #expect(run.completed == 0)
        #expect(run.results.rows.isEmpty)
    }

    @Test func aNewSearchIgnoresTheOldOnesLateAnswers() async {
        let run = BookSourceSearchRun { _, query in
            try? await Task.sleep(for: .milliseconds(query == "old" ? 80 : 1))
            return [Self.book(query + " book")]
        }
        run.start("old", sources: [Self.source("a")])
        run.start("new", sources: [Self.source("a")])
        try? await Task.sleep(for: .milliseconds(200))
        #expect(run.results.rows.map(\.name) == ["new book"])
        #expect(run.completed == 1)
    }

    @Test func nothingIsAskedOfASourceThatCannotSearch() async {
        let log = Log()
        let run = BookSourceSearchRun { source, _ in await log.begin(source.sourceName); return [] }
        let silent = BookSourceSnapshot(sourceURL: "https://quiet.test", sourceName: "quiet")
        run.start("x", sources: [silent, Self.source("a"), Self.source("a")])
        await waitUntil { !run.isInProgress }
        #expect(run.total == 1)
        #expect(await log.asked == ["a"])
    }

    @Test func titlesCompareAcrossScriptsAndWidths() {
        #expect(SourceSearchMatchKey.fold("三體！") == SourceSearchMatchKey.fold("三体"))
        #expect(SourceSearchMatchKey.fold("ＡＢＣ 1") == "abc1")
        #expect(SourceSearchMatchKey.compatible("刘慈欣", "刘慈欣著"))
        #expect(!SourceSearchMatchKey.compatible("a", "ab"))
    }
}
