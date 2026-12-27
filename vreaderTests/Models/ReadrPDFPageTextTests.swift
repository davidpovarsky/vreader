import Foundation
import Testing
@testable import vreader

@Suite("Page-local PDF geometry in UTF-16")
struct ReadrPDFPageTextTests {
    private func glyphs(_ source: String, _ positions: [(Int, Int)]) -> [ReadrPDFGlyph] {
        var offset = 0
        var result = [ReadrPDFGlyph]()
        for character in source {
            let text = String(character)
            let range = NSRange(location: offset, length: text.utf16.count)
            offset += range.length
            if character.isWhitespace { continue }
            let (x, y) = positions[result.count]
            result.append(.init(text: text, range: range,
                bounds: CGRect(x: x, y: y, width: 6, height: 10)))
        }
        return result
    }

    private var columns: ReadrPDFPageText {
        // Native stream interleaves both columns and reverses words on each row.
        let text = "גד\nאב\nקל\nים\nזח\nהו\nבן\nטל"
        let points = [100, 117, 10, 27, 100, 117, 10, 27].enumerated().flatMap { index, x in
            [(x + 6, index < 4 ? 80 : 60), (x, index < 4 ? 80 : 60)]
        }
        return .init(source: text, glyphs: glyphs(text, points))
    }

    @Test func dragUsesBothFullLinesAndNoOtherColumn() throws {
        let model = columns
        let start = CGPoint(x: 128, y: 85)
        let end = CGPoint(x: 101, y: 64)
        let span = try #require(model.selection(from: start, to: end))
        #expect(span.text == "אב גד\nהו זח")
        #expect(model.selection(from: end, to: start)?.range == span.range)
        #expect(span.rectangles.count == 2)
        #expect(span.rectangles.allSatisfy { $0.minX == 100 && $0.maxX == 129 })
        #expect(model.span(rectangles: span.rectangles)?.range == span.range)
        #expect(model.selection(from: start, to: CGPoint(x: 12, y: 65))?.text == span.text)
        #expect(model.selection(from: CGPoint(x: -200, y: 0), to: end) == nil)
    }

    @Test func snippetDoesNotCrossFromBottomOfRightColumnIntoLeftColumn() throws {
        let model = columns
        let matches = ReadrPDFSearchRanges.ranges(of: "זח", in: model.text, normalized: true)
        let match = try #require(matches.first)
        #expect(ReadrPDFSearchRanges.snippet(in: model.text, range: match) == "אב גד הו זח")
        let other = try #require(ReadrPDFSearchRanges.ranges(of: "ים קל", in: model.text, normalized: false).first)
        #expect(ReadrPDFSearchRanges.snippet(in: model.text, range: other) == "ים קל טל בן")
    }

    @Test func partialEnglishRunInHebrewDoesNotCoverUnselectedLetters() throws {
        let source = "אבגד ABC סיום"
        let positions = [96,90,84,78,54,60,66,42,36,30,24].map { ($0, 42) }
        let model = ReadrPDFPageText(source: source, glyphs: glyphs(source, positions))
        let span = try #require(model.selection(from: CGPoint(x: 98, y: 46), to: CGPoint(x: 56, y: 46)))
        #expect(span.text == "אבגד A")
        #expect(span.rectangles.count == 2)
        #expect(!span.rectangles.contains { $0.contains(CGPoint(x: 63, y: 46)) })
        #expect(model.span(rectangles: span.rectangles)?.range == span.range)
    }

    @Test func nativeRangesAreDisjointAndReversible() throws {
        let model = columns
        let span = try #require(model.span(for: NSRange(location: 1, length: 4)))
        #expect(span.text == "ב גד")
        #expect(span.fragments.map(\.range) == [NSRange(location: 4, length: 1), NSRange(location: 0, length: 2)])
        #expect(model.ranges(forNative: NSRange(location: 3, length: 2)) == [NSRange(location: 0, length: 2)])
        #expect(model.offset(at: CGPoint(x: 124, y: 85)) == 0)
        #expect(model.offset(at: CGPoint(x: 60, y: 85)) == nil)
        #expect(model.span(for: NSRange(location: 2, length: 1)) == nil)
        #expect(model.span(for: NSRange(location: Int.max, length: 1)) == nil)
        #expect(model.ranges(forNative: NSRange(location: 1, length: Int.max)).isEmpty)
    }

    @Test func equalTextAtAnotherPositionFailsValidation() throws {
        let source = "דברי דברי"
        let model = ReadrPDFPageText(source: source, glyphs: glyphs(source,
            [76,70,64,58,40,34,28,22].map { ($0, 42) }))
        let first = try #require(model.span(for: NSRange(location: 0, length: 4)))
        let second = try #require(model.span(for: NSRange(location: 5, length: 4)))
        #expect(first.text == second.text)
        #expect(first.matches(rectangles: first.rectangles))
        #expect(!first.matches(rectangles: second.rectangles))
        #expect(!first.matches(rectangles: [first.rectangles[0].union(second.rectangles[0])]))
        #expect(!first.matches(rectangles: [.null]))
    }

    @Test func correctPagesKeepExactSpacingAndUTF16() throws {
        let text = "  שָׁם  פה\r\nכן  "
        let model = ReadrPDFPageText(source: text, glyphs: glyphs(text,
            [(52,70),(46,70),(34,70),(28,70),(52,50),(46,50)]))
        #expect(model.text.utf16.elementsEqual(text.utf16))
        #expect(model.span(for: NSRange(location: 2, length: 3))?.text == "שָׁ")
        let en = "😀 A  B\nC"
        let latin = ReadrPDFPageText(source: en, glyphs: glyphs(en, [(0,50),(10,50),(30,50),(0,30)]))
        #expect(latin.text == en)
        #expect(latin.span(for: NSRange(location: 0, length: 1)) == nil)
        #expect(latin.selection(from: CGPoint(x: 2, y: 55), to: CGPoint(x: 32, y: 55))?.text == "😀 A  B")
    }

    @Test func sameBaselineBreaksAreRepairedWithoutLosingTrueLineEndings() {
        let source = "אב\nגד\nהו"
        let positions = [(42,52),(36,52),(26,52),(20,52),(42,36),(36,36)]
        let model = ReadrPDFPageText(source: source, glyphs: glyphs(source, positions))
        #expect(model.text == "אב גד\nהו")
    }

    @Test func scalarMatchBesideNiqqudStillUsesTheGraphemeBox() throws {
        let source = "שָׁם"
        let model = ReadrPDFPageText(source: source, glyphs: glyphs(source, [(24,42),(18,42)]))
        let hit = try #require(model.span(for: NSRange(location: 0, length: 1)))
        #expect(hit.text == "ש")
        #expect(hit.fragments.first?.range == NSRange(location: 0, length: 3))
        #expect(hit.rectangles == [CGRect(x: 24, y: 42, width: 6, height: 10)])
    }

    @Test func missingGeometryDoesNotEraseSourceOrInventCoverage() {
        let source = "גד אב"
        let partial = ReadrPDFPageText(source: source, glyphs: Array(glyphs(source,
            [(26,50),(20,50),(46,50),(40,50)]).dropFirst()))
        #expect(partial.text == source)
        #expect(partial.span(for: NSRange(location: 0, length: 5)) == nil)
        #expect(partial.span(for: NSRange(location: 3, length: 2))?.text == "אב")
        #expect(ReadrPDFPageText(source: "", glyphs: []).text.isEmpty)
    }
}
