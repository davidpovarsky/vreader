import Foundation
import Testing
@testable import vreader

@MainActor
struct YueduReaderKitTests {
    private let book = DocumentFingerprint(scheme: "test", value: "abc")

    private func place(_ href: String?, _ progression: Double? = nil, page: Int? = nil) -> Locator {
        Locator(bookFingerprint: book, href: href, progression: progression, totalProgression: nil, cfi: nil,
                page: page, charOffsetUTF16: nil, charRangeStartUTF16: nil, charRangeEndUTF16: nil,
                textQuote: nil, textContextBefore: nil, textContextAfter: nil)
    }

    private func defaults() throws -> UserDefaults {
        let name = "YueduReaderKitTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // The stored values are what a reader's choice survives an update by.
    @Test func interfaceNamesAndStoredValues() {
        #expect(ReaderInterfaceKit.allCases.map(\.rawValue) == ["asufot", "yuedu"])
        #expect(ReaderInterfaceKit.asufot.title == AppBrand.name)
        #expect(ReaderInterfaceKit.yuedu.title == "Yuedu")
    }

    @Test func pagesKeepTheirRoomInBothInterfaces() {
        #expect(ReaderBottomChrome.reservedHeight(for: .yuedu, layout: .paged)
            == ReaderBottomChrome.reservedHeight(for: .asufot, layout: .paged))
        #expect(ReaderBottomChrome.reservedHeight(for: .asufot, layout: .scroll) == ReaderBottomChrome.reservedHeight)
        #expect(ReaderBottomChrome.reservedHeight(for: .yuedu, layout: .scroll) > ReaderBottomChrome.reservedHeight)
    }

    @Test func lastToFirstKeepsChaptersUnderTheirHeading() {
        let items = [("A", 0), ("a1", 1), ("a2", 1), ("B", 0), ("b1", 1)]
        #expect(YueduChapterOrder.descending.arranged(items, level: \.1).map(\.0) == ["B", "b1", "A", "a2", "a1"])
        #expect(YueduChapterOrder.ascending.arranged(items, level: \.1).map(\.0) == items.map(\.0))
    }

    @Test func orderIsKeptForOneBook() throws {
        let defaults = try defaults()
        YueduChapterOrder.descending.store(for: "one", defaults: defaults)
        #expect(YueduChapterOrder.stored(for: "one", defaults: defaults) == .descending)
        #expect(YueduChapterOrder.stored(for: "two", defaults: defaults) == .ascending)
        YueduChapterOrder.ascending.store(for: "one", defaults: defaults)
        #expect(YueduChapterOrder.stored(for: "one", defaults: defaults) == .ascending)
    }

    @Test func positionsCountKilobytesAcrossTheBook() {
        let positions = ReaderBookPositions(items: [("a", 100), ("b", 4096), ("c", 1025)])
        #expect(positions.total == 7)
        #expect(positions.page(of: place("a", 0.9)) == 1)
        #expect(positions.page(of: place("b")) == 2)
        #expect(positions.page(of: place("b", 0.5)) == 4)
        #expect(positions.page(of: place("c", 1)) == 7)
        #expect(positions.page(of: place("elsewhere")) == nil)
    }

    @Test func positionsAreReadFromAnEPUB() async throws {
        let url = try #require(Bundle.main.url(forResource: "mini-epub3", withExtension: "epub")
            ?? Bundle.main.url(forResource: "mini-epub3", withExtension: "epub", subdirectory: "DebugFixtures"))
        let names = await ZIPReaderEntries.documents(in: url)
        #expect(!names.isEmpty)
        let positions = await ReaderBookPositions.read(epub: url, spineHrefs: names)
        #expect((positions?.total ?? 0) >= names.count)
        #expect(await ReaderBookPositions.read(epub: url, spineHrefs: ["no-such-chapter.xhtml"]) == nil)
    }

    @Test func marksAreGroupedByChapterInReadingOrder() {
        func mark(_ page: Int) -> YueduMark {
            YueduMark(id: UUID(), source: .bookmark, locator: place(nil, page: page), text: nil, note: nil, date: .now)
        }
        let groups = YueduMarkGroup.group([mark(12), mark(3), mark(10), mark(0)]) {
            guard let page = $0.page, page > 0 else { return nil }
            return page / 10
        }
        #expect(groups.map(\.id) == [-1, 0, 1])
        #expect(groups.last?.marks.compactMap(\.locator.page) == [10, 12])
    }

    // A page asked for by the book card opens only after the card has gone.
    @Test func bookCardOpensItsPageAfterClosing() async {
        var card = YueduBookCardState()
        card.open()
        #expect(card.isPresented)
        await confirmation { opened in
            card.close { opened() }
            #expect(!card.isPresented)
            card.didDisappear()
            for _ in 0..<20 { await Task.yield() }
        }
        card.didDisappear()
        #expect(!card.isPresented)
    }

    @Test func pageTurnFollowsTheLayout() {
        #expect(YueduPageTurnOption.allCases.count == 4)
        for option in YueduPageTurnOption.allCases { #expect(!option.title.isEmpty) }
    }
}

private enum ZIPReaderEntries {
    static func documents(in url: URL) async -> [String] {
        guard let zip = try? ZIPReader(fileURL: url) else { return [] }
        return await zip.listEntries().map(\.path).filter { $0.hasSuffix(".xhtml") }
    }
}
