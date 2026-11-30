#if canImport(UIKit)
import CoreGraphics
import Foundation
import Testing
@testable import vreader

@Suite("Readr narration captured selection origin")
@MainActor
struct ReadrNarrationSelectionOriginTests {
    @Test func chapterOriginIsCapturedWithoutChangingExistingActionRange() {
        let local = TextSelectionInfo(selectedText: "שָׁלוֹם", startUTF16: 12, endUTF16: 19)
        let captured = local.capturingDocumentOrigin(baseOffsetUTF16: 500)
        #expect(captured.documentStartUTF16 == 512)
        #expect(captured.startUTF16 == 12 && captured.endUTF16 == 19)
        #expect(captured.selectedText == local.selectedText)
        let later = local.capturingDocumentOrigin(baseOffsetUTF16: 900)
        #expect(captured.documentStartUTF16 == 512)
        #expect(later.documentStartUTF16 == 912)
    }

    @Test func continuousChunkRangeIsAlreadyGlobalAndNeverAddsChapterTwice() throws {
        let info = try #require(TXTBridgeShared.selectionInfo(text: "Some text.", range: NSRange(location: 5, length: 4),
            chunkOffset: 400, documentBaseOffsetUTF16: 0))
        #expect(info.startUTF16 == 405 && info.documentStartUTF16 == 405)
    }

    @Test func nativePageCapturesConfiguredChapterAndUnknownOriginStaysUnknown() throws {
        let selection = ReadrNativePageSelection()
        selection.configure(text: "First. Second.", pageRange: NSRange(location: 7, length: 7),
            map: .identity(sourceLength: 14), documentBaseOffsetUTF16: 500)
        let first = try #require(selection.selectionInfo(for: NSRange(location: 0, length: 6)))
        #expect(first.selectedText == "Second")
        #expect(first.startUTF16 == 7 && first.documentStartUTF16 == 507)
        selection.configure(text: "First. Second.", pageRange: NSRange(location: 7, length: 7),
            map: .identity(sourceLength: 14), documentBaseOffsetUTF16: nil)
        let unknown = try #require(selection.selectionInfo(for: NSRange(location: 0, length: 6)))
        #expect(first.documentStartUTF16 == 507)
        #expect(unknown.documentStartUTF16 == nil)
        let plan = ReadrNarrationSourceBuilder.selection(unknown, format: .txt, bookKey: "book", title: "Book")
        #expect(plan.context.documentOffsetUTF16 == nil)
    }

    @Test func storedTextHighlightRetainsItsAlreadyGlobalAnchor() throws {
        let content = HighlightPopoverContent(id: UUID(), note: nil, highlightedText: "Text", colorName: "yellow",
            createdAt: .distantPast, chapter: nil, sourceRect: .zero,
            anchor: .text(sourceUnitId: "chapter", startUTF16: 200, endUTF16: 204))
        let action = try #require(ReadrAnnotationReaderAction(action: .read, content: content))
        #expect(action.selection.documentStartUTF16 == 200)
        #expect(action.selection.startUTF16 == 200)
        let plan = ReadrNarrationSourceBuilder.selection(action.selection, format: .txt, bookKey: "book", title: "Book")
        #expect(plan.context.documentOffsetUTF16 == 200)
    }
}
#endif
