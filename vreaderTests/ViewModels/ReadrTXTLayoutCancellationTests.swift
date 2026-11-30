import Testing
import Foundation
@testable import vreader

@Suite("Readr TXT layout preparation cancellation")
@MainActor
struct ReadrTXTLayoutCancellationTests {
    @Test func newerLayoutSupersedesAnOlderSuspendedChapterLoad() async throws {
        let transition = ReadrTXTLayoutTransition()
        let index = ReadrTXTLayoutFixture.openResult().chapterIndex
        let loader = SuspendedLayoutLoader(text: ReadrTXTLayoutFixture.texts.joined())
        var committed: [ReadrTXTPreparedLayout] = []
        let old = Task {
            await transition.perform(to: .paged, index: index, loader: loader, sourceOffset: 20) {
                committed.append($0); return true
            }
        }
        await loader.waitUntilSuspended()
        #expect(transition.isPreparing)
        let newerOffset = index.chapters[1].globalStartUTF16 + 30
        let newer = await transition.perform(to: .scroll, index: index, loader: loader,
                                            sourceOffset: newerOffset) {
            #expect(transition.isPreparing)
            committed.append($0); return true
        }
        await loader.resume()
        #expect(newer)
        #expect(await old.value == false)
        #expect(committed.count == 1)
        #expect(committed.first?.globalOffset == newerOffset)
        #expect(committed.first?.continuous == true)
        #expect(!transition.isPreparing)
    }

    @Test func cancelledOrClosedPreparationCannotCommitLate() async {
        let transition = ReadrTXTLayoutTransition()
        let index = ReadrTXTLayoutFixture.openResult().chapterIndex
        let loader = SuspendedLayoutLoader(text: ReadrTXTLayoutFixture.texts.joined())
        var commits = 0
        let pending = Task {
            await transition.perform(to: .paged, index: index, loader: loader, sourceOffset: 20) { _ in
                commits += 1; return true
            }
        }
        await loader.waitUntilSuspended()
        transition.cancel()
        pending.cancel()
        await loader.resume()
        #expect(await pending.value == false)
        #expect(commits == 0)
        #expect(!transition.isPreparing)
        #expect(transition.errorMessage == nil)
    }

    @Test func failedDecodeNeverPublishesAPartialSurface() async {
        let transition = ReadrTXTLayoutTransition()
        let index = ReadrTXTLayoutFixture.openResult().chapterIndex
        var commits = 0
        let result = await transition.perform(to: .paged, index: index,
            loader: FailingLayoutLoader(), sourceOffset: 10) { _ in commits += 1; return true }
        #expect(!result)
        #expect(commits == 0)
        #expect(!transition.isPreparing)
        #expect(transition.errorMessage != nil)
    }

    @Test func unknownChapterOffsetsDoNotAdvertiseNativePaging() {
        let chapter = TXTChapter(index: 0, title: "Legacy", startByte: 0, endByte: 100,
            globalStartUTF16: -1, textLengthUTF16: 100)
        let index = TXTChapterIndex(chapters: [chapter], totalBytes: 100,
            detectedEncoding: "UTF-8", totalTextLengthUTF16: 100)
        #expect(!ReadrTXTLayoutTransition.supports(index: index))
    }
}

private actor SuspendedLayoutLoader: ReadrTXTLayoutLoading {
    let text: String
    private var didSuspend = false
    private var blocked: CheckedContinuation<Void, Never>?
    private var waiting: [CheckedContinuation<Void, Never>] = []
    init(text: String) { self.text = text }

    func loadChapter(_ chapter: TXTChapter) async throws -> String {
        if !didSuspend {
            didSuspend = true
            await withCheckedContinuation { continuation in
                blocked = continuation
                waiting.forEach { $0.resume() }
                waiting = []
            }
        }
        return (text as NSString).substring(with:
            NSRange(location: chapter.globalStartUTF16, length: chapter.textLengthUTF16))
    }
    func fullDecodedText() async throws -> String { text }
    func waitUntilSuspended() async {
        if blocked != nil { return }
        await withCheckedContinuation { waiting.append($0) }
    }
    func resume() { blocked?.resume(); blocked = nil }
}

private struct FailingLayoutLoader: ReadrTXTLayoutLoading {
    func loadChapter(_ chapter: TXTChapter) async throws -> String { throw Failure.decode }
    func fullDecodedText() async throws -> String { throw Failure.decode }
    private enum Failure: Error { case decode }
}
