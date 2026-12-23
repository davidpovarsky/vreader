#if canImport(UIKit)
import Foundation
import Testing
@testable import vreader

@Suite("Listening to an online book")
@MainActor
struct OnlineBookNarrationTests {
    private let chapter = OnlineNarrationChapters.Chapter(
        text: "Chapter 2\n\nOne sentence. Another one.", title: "Chapter 2", startUTF16: 2_048 << 20, localOffsetUTF16: 11)

    @Test func theChapterOnScreenIsReadFromThePlace() throws {
        let plan = try ReadrNarrationSourceBuilder.onlineChapter(chapter, bookKey: "txt:k:1", title: "Book")
        #expect(plan.text == chapter.text)
        #expect(plan.fromOffset == 11)
        #expect(plan.context.documentOffsetUTF16 == chapter.startUTF16)
        #expect(plan.context.chapters.map(\.title) == ["Chapter 2"])
        #expect(plan.context.chapters.first?.rangeUTF16 == 0..<chapter.text.utf16.count)
    }

    /// The assistant's source of an open online book is what the listen button finds first.
    @Test func listeningStartsFromTheSourceTheAssistantUses() async throws {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64), fileByteCount: 1, format: .txt)
        let shown = OnlineBookChapterText(title: chapter.title, url: "u", startUTF16: chapter.startUTF16, text: chapter.text)
        let open = AIOnlineBookDocumentProvider(fingerprint: fingerprint, current: { (shown, 11) }, stored: { [shown] })
        let plan = try await ReadrNarrationSourceBuilder.build(provider: open, title: "Book", toc: [])
        #expect(plan.text == chapter.text && plan.fromOffset == 11)
        #expect(plan.context.bookKey == fingerprint.canonicalKey)
        #expect(plan.context.documentOffsetUTF16 == chapter.startUTF16)

        let closed = AIOnlineBookDocumentProvider(fingerprint: fingerprint, current: { nil }, stored: { [shown] })
        await #expect(throws: ReadrNarrationSourceError.documentUnavailable) {
            _ = try await ReadrNarrationSourceBuilder.build(provider: closed, title: "Book", toc: [])
        }
    }

    @Test func aReaderIsAskedOnlyWhileItIsOpen() {
        let reader = UUID()
        #expect(OnlineNarrationChapters.chapter(for: reader) == nil)
        OnlineNarrationChapters.register(reader) { chapter }
        #expect(OnlineNarrationChapters.chapter(for: reader) == chapter)
        OnlineNarrationChapters.remove(reader)
        #expect(OnlineNarrationChapters.chapter(for: reader) == nil)
    }

    @Test func theEndOfTheChapterHasNothingLeft() {
        let end = OnlineNarrationChapters.Chapter(text: "Short", title: "T", startUTF16: 0, localOffsetUTF16: 5)
        #expect(throws: ReadrNarrationSourceError.noRemainingText) {
            _ = try ReadrNarrationSourceBuilder.onlineChapter(end, bookKey: "k", title: "B")
        }
    }
}
#endif
