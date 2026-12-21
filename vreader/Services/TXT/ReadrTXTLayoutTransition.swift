import Foundation
import Observation

/// The existing chapter loader supplies both representations of the same
/// decoded source. The protocol allows cancellation/failure ordering tests.
protocol ReadrTXTLayoutLoading: Sendable {
    func loadChapter(_ chapter: TXTChapter) async throws -> String
    func fullDecodedText() async throws -> String
}

extension TXTChapterContentLoader: ReadrTXTLayoutLoading {}

struct ReadrTXTPreparedLayout: Sendable {
    let continuous: Bool
    let text: String
    let chunks: TXTContinuousChunkBuilder.Result?
    let chapterIndex: Int
    let globalOffset: Int
    let localOffset: Int

    var surfaceRestoreOffset: Int { continuous ? globalOffset : localOffset }
}

/// Prepares a renderer handoff without changing its owner until all source
/// content is ready. New requests and reader teardown invalidate old loads.
@MainActor @Observable
final class ReadrTXTLayoutTransition {
    private(set) var isPreparing = false
    private(set) var errorMessage: String?
    private var generation: UInt64 = 0

    nonisolated static func supports(index: TXTChapterIndex?) -> Bool {
        guard let index, !index.chapters.isEmpty, index.totalTextLengthUTF16 > 0 else { return false }
        var expectedStart = 0
        for (position, chapter) in index.chapters.enumerated() {
            guard chapter.index == position, chapter.globalStartUTF16 == expectedStart,
                  chapter.textLengthUTF16 > 0,
                  chapter.textLengthUTF16 <= index.totalTextLengthUTF16 - expectedStart else { return false }
            expectedStart += chapter.textLengthUTF16
        }
        return expectedStart == index.totalTextLengthUTF16
    }

    func cancel() {
        generation &+= 1
        isPreparing = false
        errorMessage = nil
    }

    func perform(
        to layout: EPUBLayoutPreference, index: TXTChapterIndex,
        loader: any ReadrTXTLayoutLoading, sourceOffset: Int,
        commit: @MainActor (ReadrTXTPreparedLayout) -> Bool
    ) async -> Bool {
        generation &+= 1
        let expectedGeneration = generation
        errorMessage = nil
        guard Self.supports(index: index), sourceOffset >= 0,
              sourceOffset <= index.totalTextLengthUTF16 else {
            isPreparing = false
            errorMessage = String(localized: "This book's current renderer cannot change layout.")
            return false
        }
        isPreparing = true
        defer { if generation == expectedGeneration { isPreparing = false } }
        do {
            try Task.checkCancellation()
            let offsets = TXTChapterOffsetIndex.build(from: index)
            let chapterIndex = offsets.chapterContaining(sourceOffset)
            let local = sourceOffset - offsets.globalStart(ofChapter: chapterIndex)
            let continuous = layout == .scroll && index.chapters.count > 1
            let text: String
            let chunks: TXTContinuousChunkBuilder.Result?
            if continuous {
                text = try await loader.fullDecodedText()
                guard text.utf16.count == index.totalTextLengthUTF16 else { throw PreparationError.sourceMismatch }
                try Task.checkCancellation()
                chunks = TXTContinuousChunkBuilder.build(fullText: text)
            } else {
                let chapter = index.chapters[chapterIndex]
                text = try await loader.loadChapter(chapter)
                guard text.utf16.count == chapter.textLengthUTF16 else { throw PreparationError.sourceMismatch }
                chunks = nil
            }
            try Task.checkCancellation()
            guard generation == expectedGeneration else { return false }
            return commit(ReadrTXTPreparedLayout(continuous: continuous, text: text, chunks: chunks,
                chapterIndex: chapterIndex, globalOffset: sourceOffset, localOffset: local))
        } catch is CancellationError {
            return false
        } catch {
            if generation == expectedGeneration {
                errorMessage = String(localized: "Couldn't change reading layout. Your place is unchanged.")
            }
            return false
        }
    }

    private enum PreparationError: Error { case sourceMismatch }
}
