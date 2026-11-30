#if canImport(UIKit)
import Testing
import Foundation
@testable import vreader

@Suite("Readr narration source cursor")
@MainActor
struct ReadrNarrationCursorTests {
    @Test func sentenceSkipPreservesUnicodeUTF16OffsetsAndDocumentOrigin() {
        let text = "First 🌍. Second שָׁלוֹם. Third."
        let second = (text as NSString).range(of: "Second").location
        let cursor = ReadrNarrationCursor(text: text, context: .init(documentOffsetUTF16: 812))
        #expect(cursor.adjacentSentenceOffset(from: 0, forward: true) == second)
        #expect(cursor.adjacentSentenceOffset(from: second, forward: false) == 0)
        #expect(cursor.documentOffset(local: second) == 812 + second)
        #expect(cursor.sentence(at: second).contains("שָׁלוֹם"))
        #expect(cursor.adjacentSentenceOffset(from: text.utf16.count - 1, forward: true) == nil)
    }

    @Test func unlocatedSelectionNeverPretendsToHaveABookCursorOrChapter() {
        let cursor = ReadrNarrationCursor(text: "Selected text", context: .unlocated)
        #expect(cursor.documentOffset(local: 0) == nil)
        #expect(cursor.chapter(at: 0) == nil)
    }

    @Test func actualChapterBoundsDriveProgressAndInvalidBoundsAreIgnored() {
        let text = "First. Second."
        let chapter = ReadrNarrationChapter(title: "Chapter Two", rangeUTF16: 7..<text.utf16.count)
        let cursor = ReadrNarrationCursor(text: text, context: .init(documentOffsetUTF16: 0,
            chapters: [.init(title: "Invalid", rangeUTF16: -10..<2), chapter]))
        #expect(cursor.chapter(at: 7) == chapter)
        #expect(cursor.chapter(at: 0) == nil)
        #expect(cursor.progress(at: 7) == 0)
        #expect(cursor.progress(at: text.utf16.count) == 1)
    }

    @Test func overflowAndSentinelOriginsRemainUnlocated() {
        let cursor = ReadrNarrationCursor(text: "Text.", context: .init(documentOffsetUTF16: NSNotFound))
        #expect(cursor.documentOffset(local: 0) == nil)
        let overflow = ReadrNarrationCursor(text: "Text.", context: .init(documentOffsetUTF16: Int.max - 1))
        #expect(overflow.documentOffset(local: 4) == nil)
    }
}
#endif
