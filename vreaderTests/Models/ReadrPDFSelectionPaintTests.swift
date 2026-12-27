import CoreGraphics
import Foundation
import Testing
@testable import vreader

@Suite("Corrected PDF selection drawing")
struct ReadrPDFSelectionPaintTests {
    /// One row per line, given in printed order from left to right.
    private func model(_ rows: [String]) -> ReadrPDFPageText {
        var source = ""
        var glyphs: [ReadrPDFGlyph] = []
        for (row, text) in rows.enumerated() {
            if row > 0 { source += "\n" }
            let right = text.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) }
            for (index, character) in text.enumerated() {
                let range = NSRange(location: source.utf16.count, length: String(character).utf16.count)
                source.append(character)
                if character.isWhitespace { continue }
                let x = right ? 200 - index * 6 : 10 + index * 6
                glyphs.append(.init(text: String(character), range: range,
                    bounds: CGRect(x: x, y: 100 - row * 20, width: 6, height: 10)))
            }
        }
        return .init(source: source, glyphs: glyphs)
    }

    @Test func hebrewHandlesSitOnTheOuterSidesOfTheSelectedText() throws {
        let model = model(["אבגדה", "וזחטי"])
        let span = try #require(model.selection(from: CGPoint(x: 197, y: 105), to: CGPoint(x: 191, y: 85)))
        let paint = try #require(ReadrPDFSelectionPaint(span, in: model))
        #expect(paint.rectangles == span.rectangles)
        #expect(paint.start.caret == CGRect(x: 200, y: 100, width: 0, height: 10))
        #expect(paint.end.caret == CGRect(x: 188, y: 80, width: 0, height: 10))
        // Dragging one end again from the other end's anchor keeps the text.
        #expect(model.selection(from: paint.start.anchor, to: paint.end.anchor)?.range == span.range)
        #expect(model.selection(from: paint.end.anchor, to: paint.start.anchor)?.range == span.range)
    }

    @Test func englishLinesStartOnTheLeft() throws {
        let model = model(["Reader", "Page"])
        let span = try #require(model.selection(from: CGPoint(x: 19, y: 105), to: CGPoint(x: 19, y: 85)))
        let paint = try #require(ReadrPDFSelectionPaint(span, in: model))
        #expect(paint.start.caret.minX == 16)
        #expect(paint.end.caret.minX == 22)
    }

    @Test func numbersAndForeignWordsDoNotTurnALine() {
        #expect(ReadrPDFSelectionPaint.readsRightToLeft(["שלום", "PDF", "12"]))
        #expect(ReadrPDFSelectionPaint.readsRightToLeft(["12", "."]))
        #expect(ReadrPDFSelectionPaint.readsRightToLeft([]))
        #expect(!ReadrPDFSelectionPaint.readsRightToLeft(["Page", "12"]))
    }
}
