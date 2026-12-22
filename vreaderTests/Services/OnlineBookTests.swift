import Foundation
import Testing
@testable import vreader

@Suite("Online books")
struct OnlineBookTests {
    private static let source = BookSourceSnapshot(
        sourceURL: "https://site.test", sourceName: "Site",
        ruleToc: BSTocRule(chapterList: "li", chapterName: "a", chapterUrl: "a@href"),
        ruleContent: BSContentRule(content: "p"))

    private func listed(_ names: String...) -> [(url: String, name: String)] {
        names.map { ("https://site.test/" + $0, $0) }
    }

    private func places(_ ledger: OnlineBookLedger) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: ledger.chapters.map { ($0.name, $0.place) })
    }

    // MARK: Identity

    @Test func theSameBookIsTheSameFile() throws {
        let one = try #require(OnlineBookIdentity(source: Self.source, address: "/book/1#top"))
        let two = try #require(OnlineBookIdentity(source: Self.source, address: "https://site.test/book/1"))
        #expect(one == two)
        #expect(one.document == two.document)
        #expect(one.fingerprint == two.fingerprint)
        #expect(OnlineBookIdentity(document: one.document) == one)
        let other = try #require(OnlineBookIdentity(source: Self.source, address: "/book/2"))
        #expect(other.fingerprint != one.fingerprint)
        // A byte that changes here makes every online book in every library another book.
        #expect(String(decoding: one.document, as: UTF8.self)
            == "ASUFA-ONLINE-BOOK/1\n{\"book\":\"https://site.test/book/1\",\"source\":\"https://site.test\"}\n")
    }

    @Test func ordinaryTextIsNoOnlineBook() {
        for text in ["", "Once upon a time", "ASUFA-ONLINE-BOOK/1\n", "ASUFA-ONLINE-BOOK/1\n{}\n",
                     "ASUFA-ONLINE-BOOK/1\n{\"book\":\"file:///etc/hosts\",\"source\":\"s\"}\n",
                     "ASUFA-ONLINE-BOOK/1\n{ \"book\":\"https://a.test/\",\"source\":\"s\"}\n"] {
            #expect(OnlineBookIdentity(document: Data(text.utf8)) == nil, "\(text)")
        }
        #expect(OnlineBookIdentity(source: Self.source, address: "javascript:void(0)") == nil)
    }

    // MARK: Places

    @Test func addedChaptersNeverMoveOldOnes() {
        var ledger = OnlineBookLedger()
        let changed1 = ledger.merge(listed("a", "b", "c"))
        #expect(changed1)
        let before = places(ledger)
        let changed2 = ledger.merge(listed("a", "b", "c"))
        #expect(!changed2)
        let changed3 = ledger.merge(listed("a", "x", "y", "b", "c", "d"))
        #expect(changed3)
        #expect(ledger.chapters.map(\.name) == ["a", "x", "y", "b", "c", "d"])
        for (name, place) in before { #expect(places(ledger)[name] == place, "\(name)") }
        #expect(ledger.chapters.map(\.place) == ledger.chapters.map(\.place).sorted())
        #expect(Set(ledger.chapters.map(\.place)).count == 6)
    }

    @Test func aChapterThatReturnsGetsItsPlaceBack() {
        var ledger = OnlineBookLedger()
        ledger.merge(listed("a", "b", "c"))
        let before = places(ledger)
        ledger.merge(listed("a", "c"))
        ledger.merge(listed("a", "n", "c"))
        #expect(places(ledger)["n"] != before["b"])
        ledger.merge(listed("a", "b", "c"))
        #expect(places(ledger) == before)
    }

    @Test func aSiteThatMovedKeepsPlacesByName() {
        var ledger = OnlineBookLedger()
        ledger.merge(listed("a", "b", "c"))
        let before = places(ledger)
        ledger.merge(["a", "b", "c", "d"].map { ("https://new.test/" + $0, $0) })
        for (name, place) in before { #expect(places(ledger)[name] == place, "\(name)") }
        #expect(ledger.chapters.count == 4)
    }

    @Test func aNewestFirstBlockAndEmptyListsDoNoHarm() {
        var ledger = OnlineBookLedger()
        ledger.merge(listed("c", "b", "a", "b", "c"))
        #expect(ledger.chapters.map(\.name) == ["a", "b", "c"])
        let before = ledger
        let changed4 = ledger.merge([])
        #expect(!changed4)
        #expect(ledger == before)
    }

    @Test func aReorderedListStaysInItsNewOrder() {
        var ledger = OnlineBookLedger()
        ledger.merge(listed("a", "b", "c", "d"))
        ledger.merge(listed("d", "a", "b", "c"))
        #expect(ledger.chapters.map(\.name) == ["d", "a", "b", "c"])
        #expect(ledger.chapters.map(\.place) == ledger.chapters.map(\.place).sorted())
        #expect(Set(ledger.chapters.map(\.place)).count == 4)
    }

    @Test func offsetsFindTheirChapter() throws {
        var ledger = OnlineBookLedger()
        ledger.merge(listed("a", "b"))
        let start = ledger.chapters[1].startUTF16
        #expect(ledger.index(containing: start) == 1)
        #expect(ledger.index(containing: start + 900) == 1)
        #expect(ledger.index(containing: start - 1) == 0)
        #expect(ledger.index(containing: 0) == 0)
        let book = try #require(OnlineBookIdentity(source: Self.source, address: "/book"))
        let locator = try #require(ledger.locator(url: "https://site.test/b", offset: 12, of: book))
        #expect(locator.charOffsetUTF16 == start + 12)
        let parsed = try #require(OnlineChapterReference.parse(locator.href))
        #expect(parsed.url == "https://site.test/b")
        #expect(parsed.offset == 12)
        #expect(OnlineChapterReference.parse("txtchapter:1:2") == nil)
    }

    @Test func searchFindsTextAtItsChaptersPlace() {
        let units = OnlineBookTXTService.searchUnits([(start: 1 << 30, text: "One\n\nAlpha"), (start: 3 << 30, text: "Two")])
        #expect(units.textUnits.map(\.text) == ["One", "Alpha", "Two"])
        #expect(units.textUnits.map(\.sourceUnitId) == ["txt:segment:0", "txt:segment:1", "txt:segment:2"])
        #expect(units.segmentBaseOffsets == [0: 1 << 30, 1: (1 << 30) + 5, 2: 3 << 30])
    }

    // MARK: Store

    private actor Site {
        var requests: [String: Int] = [:]
        var isDown = false
        func setDown(_ down: Bool) { isDown = down }
        func page(_ url: URL) throws -> String {
            requests[url.path, default: 0] += 1
            if isDown { throw URLError(.notConnectedToInternet) }
            if url.path == "/book" { return "<ul><li><a href=\"/1\">One</a></li><li><a href=\"/2\">Two</a></li></ul>" }
            return "<div><p>Text of \(url.path)</p></div>"
        }
    }

    private func makeStore(_ site: Site) -> OnlineBookStore {
        OnlineBookStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("online-" + UUID().uuidString)) {
            BookSourcePipeline(fetchHTML: { url, _ in try await site.page(url) })
        }
    }

    @Test func aBookKnownOnlyByItsIdentityReadsItsContentsAndChapters() async throws {
        let site = Site()
        let store = makeStore(site)
        let book = try #require(OnlineBookIdentity(source: Self.source, address: "/book"))
        let service = OnlineBookTXTService(book: book, store: store) { _ in Self.source }
        let opened = try await service.openChapterBased(url: URL(fileURLWithPath: "/unused"))
        #expect(opened.chapterIndex.chapters.map(\.title) == ["One", "Two"])
        #expect(opened.onDemandChapterURLs == ["https://site.test/1", "https://site.test/2"])
        let text = try await opened.contentLoader.loadChapter(opened.chapterIndex.chapters[1])
        #expect(text == "Two\n\nText of /2\n")
        await #expect(throws: (any Error).self) { _ = try await opened.contentLoader.fullDecodedText() }
    }

    @Test func chaptersReadOnceAreThereOffline() async throws {
        let site = Site()
        let store = makeStore(site)
        let book = try #require(OnlineBookIdentity(source: Self.source, address: "/book"))
        let lookup: OnlineBookStore.SourceLookup = { _ in Self.source }
        let ledger = try await store.contents(of: book, source: lookup)
        async let first = store.text(of: ledger.chapters[0], in: book, source: lookup)
        async let again = store.text(of: ledger.chapters[0], in: book, source: lookup)
        let both = try await (first, again)
        #expect(both.0 == both.1)
        let count = await site.requests["/1"]
        #expect(count == 1, "Asked for twice at once, fetched once")

        await site.setDown(true)
        let offline = try await store.text(of: ledger.chapters[0], in: book) { _ in nil }
        #expect(offline == both.0)
        await #expect(throws: OnlineBookError.sourceMissing) {
            _ = try await store.text(of: ledger.chapters[1], in: book) { _ in nil }
        }
        let stored = await store.storedChapters(of: book)
        #expect(stored.map(\.chapter.name) == ["One"])
    }

    @Test func storedChaptersCanBeReadAndSharedWithoutTheNetwork() async throws {
        let site = Site()
        let store = makeStore(site)
        let book = try #require(OnlineBookIdentity(source: Self.source, address: "/book"))
        let file = try book.writeDocument()
        defer { try? FileManager.default.removeItem(at: file) }
        let lookup: OnlineBookStore.SourceLookup = { _ in Self.source }
        let ledger = try await store.contents(of: book, source: lookup)
        #expect(try await OnlineBookText.exportFile(fileURL: file, title: "T", store: store) == nil, "Nothing stored yet")
        _ = try await store.text(of: ledger.chapters[1], in: book, source: lookup)
        let stored = try #require(await OnlineBookText.storedChapters(fileURL: file, store: store))
        #expect(stored.map(\.title) == ["Two"])
        #expect(stored.first?.startUTF16 == ledger.chapters[1].startUTF16)
        #expect(stored.first?.url == "https://site.test/2")
        let shared = try #require(try await OnlineBookText.exportFile(fileURL: file, title: "A/B: Book", store: store))
        #expect(shared.lastPathComponent == "AB Book.txt")
        #expect(try String(contentsOf: shared, encoding: .utf8) == "A/B: Book\n\nTwo\n\nText of /2\n")
        let ordinary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("Just text".utf8).write(to: ordinary)
        #expect(await OnlineBookText.storedChapters(fileURL: ordinary, store: store) == nil)
    }

    @Test @MainActor func theOpenChapterIsOfferedOnlyWhileTheReaderIsOpen() {
        let reader = UUID()
        #expect(OnlineBookText.currentChapter(readerToken: reader) == nil)
        OnlineNarrationChapters.register(reader) {
            .init(text: "Two", title: "Two", url: "https://site.test/2", startUTF16: 7 << 20, localOffsetUTF16: 1)
        }
        let current = OnlineBookText.currentChapter(readerToken: reader)
        #expect(current?.chapter.url == "https://site.test/2")
        #expect(current?.localOffsetUTF16 == 1)
        OnlineNarrationChapters.remove(reader)
        #expect(OnlineBookText.currentChapter(readerToken: reader) == nil)
    }

    @Test func theReasonAChapterFailedReachesTheReader() async throws {
        let site = Site()
        let store = makeStore(site)
        let book = try #require(OnlineBookIdentity(source: Self.source, address: "/book"))
        let service = OnlineBookTXTService(book: book, store: store) { _ in nil }
        await #expect(throws: OnlineBookError.sourceMissing) {
            _ = try await service.openChapterBased(url: URL(fileURLWithPath: "/unused"))
        }
        await #expect(throws: OnlineBookError.sourceMissing) {
            _ = try await service.open(url: URL(fileURLWithPath: "/unused"))
        }
    }
}
