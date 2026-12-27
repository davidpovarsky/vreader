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

    @Test func printedBracketShapesBecomeLogicalWithoutMovingOffsets() throws {
        for (printed, logical) in [
            ("גואל )זוה״ק ח״ב קטו:( והיות", "גואל (זוה״ק ח״ב קטו:) והיות"),
            ("א( ב( ]שם[.", "א) ב) [שם]."),
            ("תחילה )New York( ועוד )דף(", "תחילה (New York) ועוד (דף)"),
            ("הנה )דף( וגם f(x) סוף )שם(", "הנה (דף) וגם f(x) סוף (שם)"),
            ("הנה )דף( see (abc) here )שם(", "הנה (דף) see (abc) here (שם)"),
            ("ראה )דף(ועוד f(x)כאן", "ראה (דף)ועוד f(x)כאן"),
            (")דף( Smith (1990) Jones (1991) Levi (1992) )שם(", "(דף) Smith (1990) Jones (1991) Levi (1992) (שם)")
        ] {
            #expect(ReadrPDFBrackets.restored(in: printed) == logical)
            #expect(ReadrPDFBrackets.restored(in: logical) == logical)
            #expect(printed.utf16.count == logical.utf16.count)
        }
        for ambiguous in ["", "שלום", ")", "( )", "הנה )דף וגם (שם", "שלום ( א )עולם",
                          "אם 3 >5 אז", "קובץ >שמור", "הנה (דף) f(x)כאן"] {
            #expect(ReadrPDFBrackets.restored(in: ambiguous) == ambiguous)
        }
        let source = "אב )גד( הו"
        let model = ReadrPDFPageText(source: source,
            glyphs: glyphs(source, (0..<8).map { (100 - $0 * 7, 40) }))
        #expect(model.text == "אב (גד) הו")
        let quote = "(גד)"
        let range = NSRange(location: 3, length: 4)
        let span = try #require(model.selectionSpan(for: range))
        #expect(span.text == quote)
        #expect(model.canVerifyDrag(span))
        // Quotes saved before and after the correction find the same place.
        for saved in [quote, ")גד("] {
            #expect(model.legacyRange(of: saved) == range)
            #expect(model.span(rectangles: span.rectangles, quote: saved)?.range == range)
        }
    }

    @Test func aSavedQuoteWithMixedBracketsNeverMovesToAnotherPlace() {
        func model(_ source: String, _ columns: [Int]) -> ReadrPDFPageText {
            ReadrPDFPageText(source: source, glyphs: glyphs(source, columns.map { (300 - $0 * 7, 40) }))
        }
        let mixed = model("גד )הו( f(x) זח", [0, 1, 2, 3, 4, 5, 9, 8, 7, 6, 10, 11])
        #expect(mixed.text == "גד (הו) f(x) זח")
        for saved in ["(הו) f(x)", ")הו( f(x)"] {
            #expect(mixed.legacyRange(of: saved) == NSRange(location: 3, length: 9))
        }
        let twice = model("הנה )א( גד", Array(0..<8))
        #expect(twice.text == "הנה (א) גד")
        #expect(twice.legacyRange(of: "א)") == NSRange(location: 5, length: 2))
        let ambiguous = model(")א( גד א) הו (ז)", Array(0..<12))
        #expect(ambiguous.legacyRanges(of: "א)").isEmpty)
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

extension ReadrPDFPageTextTests {
    @Test func damagedFooterDoesNotShortenVerifiedDrag() throws {
        let source = "גד\nאב\nזח\nהו\nסוף"
        let positions = [(26,80),(20,80),(46,80),(40,80),(26,60),(20,60),(46,60),(40,60),(46,20),(40,20),(34,20)]
        let model = ReadrPDFPageText(source: source, glyphs: Array(glyphs(source, positions).dropLast()))
        let selected = try #require(model.selection(from: CGPoint(x: 49,y: 84), to: CGPoint(x: 22,y: 65)))
        #expect(selected.text == "אב גד\nהו זח")
        #expect(model.text.hasSuffix("סוף"))
        #expect(model.span(for: (model.text as NSString).range(of: "סוף")) == nil)
    }

    @Test func nativeSpacingWinsOverAmbiguousTracking() {
        for spacing in [0.19, 0.3, 0.65, 0.9] {
            let source = "  בראשיתכם\r\n"
            var boxes = glyphs(source, (0..<8).map { (54 - $0 * 6, 60) })
            for i in boxes.indices {
                let g = boxes[i]
                boxes[i] = .init(text: g.text, range: g.range,
                    bounds: g.bounds.offsetBy(dx: -CGFloat(i / 3) * spacing, dy: 0))
            }
            #expect(ReadrPDFPageText(source: source, glyphs: boxes).text.utf8.elementsEqual(source.utf8))
        }
    }

    @Test func savedTrailingAndLeadingSyntheticWhitespaceRetainsQuote() throws {
        let model = columns
        let span = try #require(model.span(for: NSRange(location: 2, length: 4)))
        #expect(span.text == " גד\n")
        #expect(model.span(rectangles: span.rectangles, quote: span.text)?.text == span.text)
    }
}

extension ReadrPDFPageTextTests {
    @Test func legacyQuoteMapsTheNativeOccurrenceEvenWhenAnotherLineNowMatches() throws {
        let source = "אב גד\nגד אב"
        let positions = [(26,80),(20,80),(46,80),(40,80),(26,60),(20,60),(46,60),(40,60)]
        let model = ReadrPDFPageText(source: source, glyphs: glyphs(source, positions))
        let mapped = model.savedRanges(forNative: NSRange(location: 0, length: 5))
        #expect(mapped.map(\.location) == [3, 0])
        let range = try #require(model.legacyRange(of: "אב גד"))
        let span = try #require(model.span(for: range))
        #expect(span.rectangles.first?.minY == 80)
        #expect(span.fragments.first?.range.location == 0)
        #expect(model.legacyRange(of: "אב") == nil)
        let contextual = try #require(model.legacyRange(of: "אב", before: "גד "))
        #expect(model.span(for: contextual)?.rectangles.first?.minY == 60)
    }

    @Test func movingFirstNativeHandleKeepsOppositeGrapheme() throws {
        let model = columns
        let native = [NSRange(location: 3, length: 2)]
        let fixed = try #require(model.stationaryEndpoint(nativeRanges: native, near: CGPoint(x: 129,y: 85), tolerance: 12))
        #expect(model.offset(at: fixed) == 1)
        #expect(model.stationaryEndpoint(nativeRanges: native, near: .zero, tolerance: 12) == nil)
        let other = try #require(model.stationaryEndpoint(nativeRanges: native, near: CGPoint(x: 116,y: 85), tolerance: 12))
        #expect(model.selection(from: other, to: CGPoint(x: 101,y: 65))?.text == "אב גד\nהו זח")
    }

    @Test func sectionBoundaryRejectsOnlyTheCrossingHit() {
        let s = "אב גד\u{2029}הו זח"
        #expect(!ReadrPDFSearchRanges.isWithinSection(s, start: 3, end: 8))
        #expect(ReadrPDFSearchRanges.isWithinSection(s, start: 0, end: 5))
        #expect(ReadrPDFSearchRanges.isWithinSection(s, start: 6, end: 11))
    }
}

extension ReadrPDFPageTextTests {
    @Test func missingGlyphWithoutNativeLineBreaksStillLeavesHealthyRowsOrdered() throws {
        let source = "גד אב זח הו סוף"
        let positions = [(26,80),(20,80),(46,80),(40,80),(26,60),(20,60),(46,60),(40,60),(46,20),(40,20),(34,20)]
        let model = ReadrPDFPageText(source: source, glyphs: Array(glyphs(source, positions).dropLast()))
        let selected = try #require(model.selection(from: CGPoint(x: 49,y: 84), to: CGPoint(x: 22,y: 65)))
        #expect(selected.text == "אב גד\nהו זח")
        #expect(model.text.hasSuffix("סוף"))
    }

    @Test func generatedGoodPagesStayByteIdentical() {
        for gap in [0, 1, 3, 8, 18, 45] {
            for space in [" ", "  ", "\t", "\u{a0}"] {
                for newline in ["\n", "\r\n"] {
                    let text = "  שָׁלוֹם" + space + "עוֹלָם" + newline + "פרק" + space + "ב״א  "
                    let positions = [84,78,72,66,60-gap,54-gap,48-gap,42-gap].map { ($0,80) }
                        + [84,78,72,66-gap,60-gap,54-gap].map { ($0,60) }
                    let model = ReadrPDFPageText(source: text, glyphs: glyphs(text, positions))
                    #expect(model.text.utf8.elementsEqual(text.utf8))
                }
            }
        }
    }
}

extension ReadrPDFPageTextTests {
    @Test func uniformlyTrackedHeadingsAndIndentedProseStayNative() {
        for step in 8...11 {
            let title = "בראשית"
            let boxes = glyphs(title, (0..<6).map { (94 - $0 * step, 60) })
            #expect(ReadrPDFPageText(source: title, glyphs: boxes).text == title)
        }
        let original = "אב גד הו זח\nטל בן ים קל"
        let x = [130,124,114,108,36,30,20,14]
        let points = x.map { ($0,80) } + x.map { ($0,60) }
        let page = ReadrPDFPageText(source: original, glyphs: glyphs(original, points))
        #expect(page.text.utf8.elementsEqual(original.utf8))
    }
}

extension ReadrPDFPageTextTests {
    @Test func unreadableColumnEdgesNeverTransferLettersBetweenColumns() {
        let source = Array(repeating: "הו זח\nאב גד", count: 4).joined(separator: "\n")
        let positions = [100, 84, 68, 52].flatMap { y in
            [111, 105, 90, 84, 38, 32, 18, 12].map { ($0, y) }
        }
        let all = glyphs(source, positions)
        for missing in all.indices {
            var visible = all
            visible.remove(at: missing)
            let page = ReadrPDFPageText(source: source, glyphs: visible)
            let words = page.text.split(whereSeparator: \.isWhitespace)
            let right: [Substring] = Array(repeating: ["הו", "זח"], count: 4).flatMap { $0 }
            let left: [Substring] = Array(repeating: ["אב", "גד"], count: 4).flatMap { $0 }
            #expect(words == right + left)
            #expect(page.sectionBreaks == [24])
        }
    }
}

extension ReadrPDFPageTextTests {
    @Test func replayUsesLiteralSelectionBoundsAndUTF16Offsets() throws {
        let json = """
        {"page":22,"string":"שָ ם","characters":[
          {"index":0,"length":2,"selection":"שָ","selectionBounds":[40,30,6,10],"characterBounds":[[7,8,6,10],null]},
          {"index":2,"length":1,"selection":" ","selectionBounds":null,"characterBounds":[null]},
          {"index":3,"length":1,"selection":"ם","selectionBounds":[10,30,6,10],"characterBounds":[[5,4,6,10]]}
        ]}
        """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data(json.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let model = try ReadrPDFGlyphDump.load(url)
        #expect(model.text == "שָ ם")
        #expect(model.bounds(at: 1)?.minX == 40)
        #expect(model.bounds(at: 3)?.minX == 10)
    }
}

/// Replay a single dump-glyphs.swift page using the same literal-selection
/// check as live capture. Character bounds are diagnostic only.
struct ReadrPDFGlyphDump: Decodable {
    struct Glyph: Decodable {
        let index: Int
        let length: Int
        let selection: String?
        let selectionMatches: Bool?
        let kind: String?
        let selectionBounds: [CGFloat]?
        let characterBounds: [[CGFloat]?]
    }
    let page: Int
    let string: String?
    let characters: [Glyph]

    static func load(_ url: URL) throws -> ReadrPDFPageText {
        let dump = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        return dump.replay()
    }

    func replay(restoring original: String? = nil) -> ReadrPDFPageText {
        let source = original ?? string ?? ""
        let restored = original as NSString?
        var capture = ReadrPDFGlyphCapture(source)
        var cursor = 0
        _ = capture.advance { range in
            while cursor < characters.count && characters[cursor].index < range.location { cursor += 1 }
            guard cursor < characters.count else { return nil }
            let item = characters[cursor]
            // Two different letters can have identical masked strings.
            guard item.index == range.location, item.length == range.length, item.selectionMatches != false,
                  let selection = item.selection, let b = item.selectionBounds, b.count == 4 else { return nil }
            let text = item.selectionMatches == true ? restored?.substring(with: range) ?? selection : selection
            return (text, CGRect(x: b[0], y: b[1], width: b[2], height: b[3]))
        }
        return .init(source: source, glyphs: capture.glyphs)
    }
}
