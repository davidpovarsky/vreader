import Testing
import Foundation
@testable import vreader

@Suite("Readr TXT chapter loads obey current navigation and reader lifetime")
@MainActor
struct ReadrTXTChapterNavigationCancellationTests {
    @Test func aNewerManualChapterWinsOverAnOlderSuspendedLoad() async throws {
        let (vm, _) = await openedReader()
        let delayed = SuspendedNavigationLoader()
        let old = Task { await vm.navigateToChapter(1, using: delayed) }
        await delayed.waitUntilSuspended()
        await vm.navigateToChapter(2)
        let expectedOffset = try #require(vm.chapterIndex?.chapters[2].globalStartUTF16)
        await delayed.resume()
        #expect(await old.value == false)
        #expect(vm.currentChapterIdx == 2)
        #expect(vm.currentChapterText == ReadrTXTLayoutFixture.texts[2])
        #expect(vm.currentOffsetUTF16 == expectedOffset)
        await vm.close()
    }

    @Test func cancellingSpeechFollowCannotRepaintTheChapterAfterItsLoadReturns() async {
        let (vm, _) = await openedReader()
        let delayed = SuspendedNavigationLoader()
        let follow = Task { await vm.navigateToChapter(1, using: delayed) }
        await delayed.waitUntilSuspended()
        follow.cancel()
        await delayed.resume()
        #expect(await follow.value == false)
        #expect(vm.currentChapterIdx == 0)
        #expect(vm.currentChapterText == ReadrTXTLayoutFixture.texts[0])
        #expect(vm.errorMessage == nil)
        await vm.close()
    }

    @Test func closeInvalidatesTheLoadedChapterBeforeItCanPublish() async {
        let (vm, _) = await openedReader()
        let delayed = SuspendedNavigationLoader()
        let pending = Task { await vm.navigateToChapter(1, using: delayed) }
        await delayed.waitUntilSuspended()
        await vm.close()
        await delayed.resume()
        #expect(await pending.value == false)
        #expect(vm.textContent == nil)
        #expect(vm.currentChapterText == nil)
        #expect(vm.errorMessage == nil)
    }

    @Test func switchingToContinuousSourceInvalidatesTheOldChapterSwap() async {
        let (vm, _) = await openedReader()
        let delayed = SuspendedNavigationLoader()
        let pending = Task { await vm.navigateToChapter(1, using: delayed) }
        await delayed.waitUntilSuspended()
        #expect(await vm.changeReadingLayout(to: .scroll, sourceOffsetUTF16: 25))
        await delayed.resume()
        #expect(await pending.value == false)
        #expect(vm.isContinuousMode)
        #expect(vm.textContent == ReadrTXTLayoutFixture.texts.joined())
        #expect(vm.currentOffsetUTF16 == 25)
        await vm.close()
    }

    @Test func anObsoleteFailureDoesNotReplaceTheNewerSuccessfulChapterWithAnError() async {
        let (vm, _) = await openedReader()
        let delayed = SuspendedNavigationLoader(fails: true)
        let old = Task { await vm.navigateToChapter(1, using: delayed) }
        await delayed.waitUntilSuspended()
        await vm.navigateToChapter(2)
        await delayed.resume()
        #expect(await old.value == false)
        #expect(vm.currentChapterIdx == 2)
        #expect(vm.errorMessage == nil)
        await vm.close()
    }

    private func openedReader() async -> (TXTReaderViewModel, MockTXTService) {
        let result = await ReadrTXTLayoutFixture.viewModel()
        await result.0.openChapterBased(url: URL(fileURLWithPath: "/tmp/readr-navigation.txt"))
        return result
    }
}

private actor SuspendedNavigationLoader: ReadrTXTLayoutLoading {
    private var blocked: CheckedContinuation<Void, Never>?
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private let fails: Bool
    init(fails: Bool = false) { self.fails = fails }

    func loadChapter(_ chapter: TXTChapter) async throws -> String {
        await withCheckedContinuation { continuation in
            blocked = continuation
            waiting.forEach { $0.resume() }
            waiting = []
        }
        if fails { throw Failure.decode }
        return ReadrTXTLayoutFixture.texts[chapter.index]
    }

    func fullDecodedText() async throws -> String { ReadrTXTLayoutFixture.texts.joined() }
    func waitUntilSuspended() async {
        if blocked != nil { return }
        await withCheckedContinuation { waiting.append($0) }
    }
    func resume() { blocked?.resume(); blocked = nil }
    private enum Failure: Error { case decode }
}
