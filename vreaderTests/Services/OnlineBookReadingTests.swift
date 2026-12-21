import Foundation
import SwiftData
import Testing
@testable import vreader

@Suite("Reading an online book")
@MainActor
struct OnlineBookReadingTests {
    nonisolated private static let source = BookSourceSnapshot(
        sourceURL: "https://site.test", sourceName: "Site",
        ruleToc: BSTocRule(chapterList: "li", chapterName: "a", chapterUrl: "a@href"),
        ruleContent: BSContentRule(content: "p"))

    private actor Site {
        var chapters = ["1", "2", "3"]
        var broken: Set<String> = []
        func list(_ names: [String]) { chapters = names }
        func breakPage(_ path: String) { broken.insert(path) }
        func page(_ url: URL) throws -> String {
            if broken.contains(url.path) { throw URLError(.notConnectedToInternet) }
            guard url.path != "/book" else {
                return "<ul>" + chapters.map { "<li><a href=\"/\($0)\">Chapter \($0)</a></li>" }.joined() + "</ul>"
            }
            return "<div><p>" + String(repeating: "Text of \(url.path). ", count: 40) + "</p></div>"
        }
    }

    private let site = Site()
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("online-" + UUID().uuidString)
    private let positions = MockPositionStore()
    private let url = URL(fileURLWithPath: "/unused.txt")

    /// A reader on this book, as the app makes one; each has its own store on the same files.
    private func reader(contentsLifetime: TimeInterval = 600) throws -> (TXTReaderViewModel, OnlineBookStore, OnlineBookIdentity) {
        let site = site
        let store = OnlineBookStore(root: root) { BookSourcePipeline(fetchHTML: { url, _ in try await site.page(url) }) }
        let book = try #require(OnlineBookIdentity(source: Self.source, address: "/book"))
        let model = TXTReaderViewModel(
            bookFingerprint: book.fingerprint,
            txtService: OnlineBookTXTService(book: book, store: store, contentsLifetime: contentsLifetime) { _ in Self.source },
            positionStore: positions,
            sessionTracker: ReadingSessionTracker(clock: MockClock(), store: MockSessionStore(), deviceId: "d"),
            deviceId: "d", positionSaveDebounceNs: 0, opensOnline: true)
        return (model, store, book)
    }

    @Test func chaptersTurnAndTheirOffsetsAreTheBooks() async throws {
        let (model, _, _) = try reader()
        await model.openContinuous(url: url)
        #expect(model.errorMessage == nil)
        #expect(model.totalChapterCount == 3)
        #expect(!model.isContinuousMode)
        #expect(model.currentChapterText?.hasPrefix("Chapter 1") == true)
        #expect(!model.hasPreviousChapter)
        await model.nextChapter()
        #expect(model.currentChapterText?.contains("Text of /2") == true)
        let second = try #require(model.chapterIndex?.chapters[1])
        #expect(second.textLengthUTF16 == model.currentChapterText?.utf16.count)
        #expect(model.currentOffsetUTF16 == second.globalStartUTF16)
        let progress = try #require(model.totalProgression)
        #expect(abs(progress - 1.0 / 3) < 0.01)
    }

    @Test func aPlaceInAnotherChapterOpensThere() async throws {
        let (model, _, _) = try reader()
        await model.openChapterBased(url: url)
        let third = try #require(model.chapterIndex?.chapters[2])
        await model.navigateToTOCTap(globalOffsetUTF16: third.globalStartUTF16 + 50)
        #expect(model.currentChapterIdx == 2)
        #expect(model.currentChapterLocalUTF16 == 50)
        #expect(model.currentOffsetUTF16 == third.globalStartUTF16 + 50)
    }

    @Test func theSavedPlaceFollowsItsChapter() async throws {
        let (model, store, book) = try reader()
        await model.openChapterBased(url: url)
        await model.navigateToGlobalOffset(try #require(model.chapterIndex?.chapters[1]).globalStartUTF16 + 70)
        #expect(OnlineChapterReference.parse(model.makeLocator().href)?.offset == 70)
        await model.close()

        // The site adds a chapter before it.
        await site.list(["1", "new", "2", "3"])
        try await store.refresh(book) { _ in Self.source }
        let (again, _, _) = try reader()
        await again.openChapterBased(url: url)
        #expect(again.totalChapterCount == 4)
        #expect(again.currentChapterIdx == 2)
        #expect(again.currentChapterLocalUTF16 == 70)
        #expect(again.currentChapterText?.contains("Text of /2") == true)
    }

    @Test func notesNameTheirChapterAndKeepTheirPlaceOnAnotherDevice() async throws {
        let (model, store, book) = try reader()
        await model.openChapterBased(url: url)
        await model.nextChapter()
        let chapter = try #require(model.chapterIndex?.chapters[1])
        let text = try #require(model.currentChapterText)
        let range = LocatorFactory.txtChapterRange(
            fingerprint: book.fingerprint, chapterLocalStart: 20, chapterLocalEnd: 30,
            chapterText: text, chapterGlobalStart: chapter.globalStartUTF16)
        let note = try #require(model.locatorForNote(range, localStart: 20))
        #expect(OnlineChapterReference.parse(note.href)?.url == "https://site.test/2")
        #expect(note.charRangeStartUTF16 == chapter.globalStartUTF16 + 20)
        #expect(note.textQuote == range?.textQuote)

        // A backup keeps the book, its place and its notes, but not the list of chapters. By then the
        // site has others before this one.
        let schema = Schema(SchemaV10.models)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let persistence = PersistenceActor(modelContainer: container)
        _ = try await persistence.insertBook(BookRecord(
            fingerprintKey: book.fingerprint.canonicalKey, title: "T", author: nil, coverImagePath: nil,
            fingerprint: book.fingerprint, provenance: ImportProvenance(source: .localCopy, importedAt: Date(), originalURLBookmarkData: nil),
            detectedEncoding: nil, addedAt: Date()))
        _ = try await persistence.addHighlight(
            locator: note, selectedText: "x", color: "yellow", note: nil, toBookWithKey: book.fingerprint.canonicalKey)
        try FileManager.default.removeItem(at: root)
        await site.list(["a", "b", "1", "2", "3"])
        try await store.restorePlaces(of: book, from: container)
        let ledger = try await store.refresh(book) { _ in Self.source }
        #expect(ledger.chapters.map(\.name) == ["Chapter a", "Chapter b", "Chapter 1", "Chapter 2", "Chapter 3"])
        #expect(ledger.chapters[3].startUTF16 == chapter.globalStartUTF16)
    }

    @Test func aNewerListIsTakenWithoutLosingThePlace() async throws {
        let (model, _, _) = try reader(contentsLifetime: 0)
        await model.openChapterBased(url: url)
        #expect(model.currentOffsetUTF16 == model.chapterIndex?.chapters[0].globalStartUTF16)
        await model.nextChapter()
        await model.navigateToTOCTap(globalOffsetUTF16: model.currentOffsetUTF16 + 30)
        let before = model.currentOffsetUTF16
        await site.list(["0", "1", "2", "3", "4"])
        await model.takeNewerOnlineContents()
        #expect(model.totalChapterCount == 5)
        #expect(model.currentChapterIdx == 2)
        #expect(model.currentChapterText?.contains("Text of /2") == true)
        #expect(model.currentOffsetUTF16 == before)
        #expect(model.chapterIndex?.chapters[2].textLengthUTF16 == model.currentChapterText?.utf16.count)
        await model.nextChapter()
        #expect(model.currentChapterText?.contains("Text of /3") == true)
    }

    @Test func aListJustFetchedIsKept() async throws {
        let (model, _, _) = try reader()
        await model.openChapterBased(url: url)
        await site.list(["0", "1", "2", "3"])
        await model.takeNewerOnlineContents()
        #expect(model.totalChapterCount == 3)
    }

    @Test func aChapterThatFailsLeavesTheOpenOne() async throws {
        await site.breakPage("/2")
        let (model, _, _) = try reader()
        await model.openChapterBased(url: url)
        await model.nextChapter()
        #expect(model.currentChapterIdx == 0)
        #expect(model.errorMessage == nil)
        #expect(model.failedChapter?.index == 1)
        #expect(!model.isFetchingChapter)
        model.forgetFailedChapter()
        #expect(model.failedChapter == nil)
    }

    @Test func aBookThatCannotOpenSaysWhy() async throws {
        await site.breakPage("/book")
        let (model, _, _) = try reader()
        await model.openContinuous(url: url)
        #expect(model.textContent == nil)
        #expect(model.errorMessage == BookSourceErrorText.text(for: URLError(.notConnectedToInternet)))
    }

    @Test func layoutsShareTheChapter() async throws {
        let (model, _, _) = try reader()
        await model.openChapterBased(url: url)
        #expect(model.canChangeReadingLayout)
        var prepared: ReadrTXTPreparedLayout?
        let changed = await model.changeReadingLayout(to: .paged, sourceOffsetUTF16: model.currentOffsetUTF16) { prepared = $0 }
        #expect(changed)
        #expect(prepared?.continuous == false)
        #expect(prepared?.text == model.currentChapterText)
    }

    @Test func nothingReadsItsFileAsText() throws {
        let book = try #require(OnlineBookIdentity(source: Self.source, address: "/book"))
        #expect(TXTService.decodeForDisplayAndSearch(book.document) == nil)
    }
}
