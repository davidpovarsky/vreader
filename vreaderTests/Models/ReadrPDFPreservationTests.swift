import Foundation
import Testing
@testable import vreader

@Suite("PDFKit text preservation")
struct ReadrPDFPreservationTests {
    typealias Layout = ReadrPDFLayoutReviewTests.Layout

    @Test(arguments: ["שלום", "רמב״ם", "שָׁלוֹם", "בית־ספר", "מג׳לה", "ספרים"])
    func mixedLetterSpacing(_ word: String) {
        for tracked in [0, 2, 4] {
            for style in 0...2 {
                var p = Layout()
                for line in 0..<4 {
                    var x: CGFloat = 240
                    for i in 0..<5 {
                        let token = i == tracked ? word : "ראשון"
                        if !p.source.isEmpty { p.source += i == 0 ? "\n" : " " }
                        if i > 0 { x -= 2 }
                        for (k, ch) in token.enumerated() {
                            let wide = i == tracked && line == 1
                            let edge = k == 0 || k == token.count - 1
                            let extra: CGFloat = !wide ? 0 : style == 0 ? 1 : edge ? (style == 1 ? 0.5 : 0) : 1
                            x -= 6 + extra
                            let range = NSRange(location: p.source.utf16.count, length: ch.utf16.count)
                            p.glyphs.append(.init(text: String(ch), range: range,
                                bounds: CGRect(x: x, y: CGFloat(100 - line * 16), width: 6 + extra, height: 10)))
                            p.source.append(ch)
                        }
                    }
                }
                let model = p.page
                #expect(model.text.utf8.elementsEqual(p.source.utf8))
                let hits = ReadrPDFSearchRanges.ranges(of: word, in: model.text, normalized: false)
                #expect(hits.count == 4)
                for hit in ReadrPDFSearchRanges.ranges(of: word, in: p.source, normalized: false) {
                    #expect(model.savedRanges(forNative: hit) == [hit])
                }
            }
        }
    }

    @Test func separateLeadersAndPageNumbersStayWithTitles() {
        for leader in ["........", "………", "······", ""] {
            var p = Layout()
            for i in 0..<5 {
                let y = CGFloat(120 - 18 * i)
                p.add("כותרת", 183, y, "\r\n")
                p.add("לפרק", 154, y)
                if !leader.isEmpty { p.add(leader, 31, y, "\n") }
                p.add(String(12 + i), 10, y, leader.isEmpty ? "\n" : " ", latin: true)
            }
            let page = p.page
            #expect(page.text.utf8.elementsEqual(p.source.utf8))
            #expect(page.sectionBreaks.isEmpty)
        }
    }

    @Test func unequalColumnsStillHaveSeparateDragsAndSearch() throws {
        for scrambled in [true, false] {
            for wide in [false, true] {
                var p = Layout()
                let short = ["ראשון", "שניה", "שלישי", "רביעי", "חמישי"]
                for n in 0..<10 {
                    let r = scrambled ? n / 2 : n % 5
                    let right = scrambled ? n.isMultiple(of: 2) : n < 5
                    let y = CGFloat(120 - r * 18)
                    if right {
                        p.add(short[r], 130, y, "\n")
                    } else {
                        if wide { p.add("שמאל", 65, y, "\n") }
                        p.add("ארוכות", 24, y, wide ? " " : "\n")
                    }
                }
                let page = p.page
                let block = short.joined(separator: "\n")
                if !scrambled { #expect(page.text.utf8.elementsEqual(p.source.utf8)) }
                #expect(page.sectionBreaks == [block.utf16.count + 1])
                let drag = try #require(page.selection(from: .init(x: 157, y: 125), to: .init(x: 133, y: 53)))
                #expect(drag.text == block)
                #expect(drag.rectangles.count == 5)
                let query = wide ? "חמישי שמאל" : "חמישי ארוכות"
                #expect(!ReadrPDFSearchRanges.isWithinSection(page.text, start: block.utf16.count - 1,
                    end: block.utf16.count + 2, sectionBreaks: page.sectionBreaks))
                #expect(ReadrPDFSearchRanges.ranges(of: query, in: page.text, normalized: true,
                                                     sectionBreaks: page.sectionBreaks).isEmpty)
                let across = query.replacingOccurrences(of: " ", with: "\n")
                #expect(ReadrPDFSearchRanges.ranges(of: across, in: page.text, normalized: false,
                                                     sectionBreaks: page.sectionBreaks).isEmpty)
            }
        }
    }

    @Test func interleavingOnlyReplacesSeparatorsInsideTheBody() {
        var p = Layout()
        p.add("מבוא", 40, 180)
        p.add("כותרת", 40, 160, "\u{2029}")
        p.add("גד", 40, 120, "\r\n\r\n")
        p.add("זח", 40, 100, "\n")
        p.add("אב", 60, 120, "\n")
        p.add("הו", 60, 100, "\n")
        p.add("סיום", 40, 60, "\u{2029}")
        p.add("סוף", 40, 40, "\n\n  ")
        let page = p.page
        let expected = "מבוא\u{2029}כותרת\r\n\r\nאב גד\nהו זח\u{2029}סיום\n\n  סוף"
        #expect(page.text.utf8.elementsEqual(expected.utf8))
        #expect(!ReadrPDFSearchRanges.isWithinSection(page.text, start: 0, end: 10))
        #expect(ReadrPDFSearchRanges.ranges(of: "מבוא\nכותרת", in: page.text, normalized: false).isEmpty)
        #expect(ReadrPDFSearchRanges.ranges(of: "מבוא כותרת", in: page.text, normalized: true).isEmpty)
        #expect(ReadrPDFSearchRanges.ranges(of: "זח סיום", in: page.text, normalized: true).isEmpty)
    }
}

extension ReadrPDFPreservationTests {
    @Test func protectedBoundariesStayInsideNativeWords() {
        for (a, b) in [("אב״", "גד"), ("אב", "״גד"), ("אב׳", "גד"), ("אב", "׳גד"),
                       ("אב־", "גד"), ("אב", "־גד"), ("אבָ", "גד"), ("אב", "גָד"),
                       ("אב", "ךגד"), ("אב", "םגד"), ("אב", "ןגד"), ("אב", "ףגד"), ("אב", "ץגד")] {
            var p = Layout()
            for row in 0..<4 {
                let y = CGFloat(100 - row * 18)
                var x: CGFloat = 200
                for token in ["ראשון", a, b, "שלישי", "רביעי"] {
                    x -= CGFloat(token.count) * 6
                    let gap = token == "ראשון" ? "\n" : (token == b && row == 1 ? "" : " ")
                    p.add(token, x, y, gap)
                    x -= 3
                }
            }
            #expect(p.page.text.utf8.elementsEqual(p.source.utf8))
        }
    }
}

private final class PDFPreservationBundle {}

extension ReadrPDFPreservationTests {
    // Recorded once by running all generators through the bc04f293 and
    // 59c0d84e models. Repeated strings, boxes and word geometries are
    // interned. The two PDFKit dumps have their own authored-text oracle.
    private struct Corpus: Decodable {
        struct Layout: Decodable {
            let source: [Int]
            let runs: [Int]
            let bc04f293: [Int]?  // Omitted when the old model returned the source.
            let preservedSeparators: String? // Old builds changed native footnote and folio breaks.
            let corrected: [Int]? // Only the later list, column and joined-run fixes.
        }

        let parts: [String]
        let rects: [[CGFloat]]
        let runs: [[Int]]
        let cases: [Layout]

        func text(_ ids: [Int]) -> String { ids.map { parts[$0] }.joined() }

        func replay(_ layout: Layout) throws -> ReadrPDFPageText {
            let source = text(layout.source)
            var offset = 0
            var boxes = layout.runs.flatMap { runs[$0] }.makeIterator()
            var glyphs = [ReadrPDFGlyph]()
            for ch in source {
                let range = NSRange(location: offset, length: ch.utf16.count)
                offset += range.length
                if ch.isWhitespace { continue }
                let next = boxes.next()
                let index = try #require(next)
                if index == -1 { continue }
                let box = rects[index]
                glyphs.append(.init(text: String(ch), range: range,
                    bounds: CGRect(x: box[0], y: box[1], width: box[2], height: box[3])))
            }
            let extra = boxes.next()
            #expect(extra == nil)
            return .init(source: source, glyphs: glyphs)
        }
    }

    @Test func recordedLayoutsPreserveCorrectBytes() throws {
        let name = "reading-order-bc04f293"
        let url = Bundle(for: PDFPreservationBundle.self).url(forResource: name, withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Fixtures/PDF/\(name).json")
        let corpus = try JSONDecoder().decode(Corpus.self, from: Data(contentsOf: url))
        #expect(corpus.cases.count == 884)
        #expect(corpus.cases.filter { $0.corrected == nil }.count == 680)
        #expect(corpus.cases.filter { $0.preservedSeparators != nil }.count == 26)
        for (index, layout) in corpus.cases.enumerated() {
            let page = try corpus.replay(layout)
            let original = corpus.text(layout.bc04f293 ?? layout.source)
            let expected = layout.preservedSeparators ?? layout.corrected.map(corpus.text) ?? original
            #expect(page.text.utf8.elementsEqual(expected.utf8), "Layout \(index) expected \(expected)")
        }
    }
}

extension ReadrPDFPreservationTests {
    @Test func untouchedParagraphsKeepNativeOrderAroundOverlappingRanges() {
        var p = Layout()
        p.add("כותרת", 40, 165)
        p.add("הקדמה", 40, 185, "\u{2029}")
        p.add("גד", 40, 125, "\r\n\r\n")
        p.add("זח", 40, 105, "\n")
        p.add("הו", 60, 105, "\n")
        p.add("אב", 60, 125, "\n")
        p.add("סיום", 40, 75, "\n\n")
        let expected = "כותרת\u{2029}הקדמה\r\n\r\nאב גד\nהו זח\n\nסיום"
        #expect(p.page.text.utf8.elementsEqual(expected.utf8))
    }

    @Test func intactParagraphsCanMoveWithTheirColumn() {
        var p = Layout()
        for x: CGFloat in [10, 100] {
            p.add(x == 10 ? "שמאל" : "ימין", x, 125, "\n")
            p.add("שורה", x, 105, "\r\n\r\n")
            p.add("נוסף", x, 85, "\u{2029}")
        }
        let expected = "ימין\r\n\r\nשורה\u{2029}נוסף\u{2029}שמאל\r\n\r\nשורה\u{2029}נוסף"
        #expect(p.page.text.utf8.elementsEqual(expected.utf8))
    }
}

extension ReadrPDFPreservationTests {
    @Test func shortFlowAcrossANarrowGutter() {
        for word in ["אחד", "מחר", "שוב"] {
            var p = Layout()
            for i in 0..<5 {
                let y = CGFloat(120 - 16 * i)
                p.add(word, 95, y, "\n")
                p.add("שמאל", 46, y, "\n")
                p.add("מילה", 18, y)
            }
            let block = Array(repeating: word, count: 5).joined(separator: "\n")
            let model = p.page
            #expect(model.sectionBreaks == [block.utf16.count + 1])
            #expect(model.selection(from: .init(x: 110, y: 125), to: .init(x: 98, y: 61))?.text == block)
        }
    }
}

extension ReadrPDFPreservationTests {
    @Test func noEmptySeparatorBetweenNewNeighbours() {
        for gap in ["", " ", "\t", "\n", "\r\n", "\u{00a0}", "\u{2028}", "\u{2029}"] {
            var p = Layout()
            let right = ["שלום", "עולם", "היום", "בלילה"]
            let left = ["ארבע", "שלוש", "שנים", "אחרון"]
            for i in right.indices {
                let y = CGFloat(100 - i * 16)
                p.add(right[i], 132, y, "\n")
                p.add(left[i], 40, y, i == 0 ? gap : "\n")
            }
            let model = p.page
            let rows = model.text.split(whereSeparator: \.isWhitespace).map(String.init)
            #expect(rows == right + left)
            #expect(ReadrPDFSearchRanges.ranges(of: "שלוםעולם", in: model.text, normalized: true,
                                                 sectionBreaks: model.sectionBreaks).isEmpty)
            if gap.isEmpty { #expect(model.text.hasPrefix("שלום\nעולם")) }
        }
    }

    @Test func unseparatedRowsAlsoRemainDistinctInNativeOrder() {
        let columns = [["שלום", "עולם", "היום", "בלילה"], ["ארבע", "שלוש", "שנים", "אחרון"],
                       ["תורה", "דברי", "הקדמה", "בקשה"]]
        for count in 1...3 {
            for position in 1..<(count * 4) {
                var page = Layout()
                for (column, lines) in columns.prefix(count).enumerated() {
                    for (i, word) in lines.enumerated() {
                        page.add(word, CGFloat(40 + (count - column - 1) * 92), CGFloat(100 - i * 16),
                                 column * 4 + i == position ? "" : "\n")
                    }
                }
                let model = page.page
                #expect(model.text.split(whereSeparator: \.isWhitespace).map(String.init) == columns.prefix(count).flatMap { $0 })
                #expect(model.entries.allSatisfy { entry in
                    (model.text as NSString).substring(with: entry.logical) == entry.glyph.text
                })
            }
        }
    }
}

extension ReadrPDFPreservationTests {
    @Test func raisedReferencesPreserveNativeAnchors() {
        for marker in ["¹", "1", "א", "*"] {
            for rise: CGFloat in [5, 6, 7, 8, 9] {
                for tail in ["", ",", "המשך"] {
                    var p = Layout()
                    p.add("כדבריו", 155, 100)
                    let reference = CGRect(x: 151, y: 100 + rise, width: 4, height: 6)
                    p.glyphs.append(.init(text: marker, range: NSRange(location: p.source.utf16.count, length: 1),
                                          bounds: reference))
                    p.source += marker
                    let quote = p.source
                    let range = NSRange(location: 0, length: quote.utf16.count)
                    if !tail.isEmpty { p.add(tail, 151 - CGFloat(tail.count * 6), 100, "") }
                    let next = p.source.utf16.count + 1
                    p.add("בספר", 155, 82, "\n")
                    p.add("השני", 126, 82)
                    let model = p.page
                    #expect(model.text.utf8.elementsEqual(p.source.utf8))
                    #expect(model.savedRanges(forNative: range) == [range])
                    #expect(model.offset(at: CGPoint(x: 176, y: 87)) == next)
                    if rise >= 7 {
                        let anchor = [CGRect(x: 155, y: 100, width: 36, height: 10), reference]
                        #expect(model.span(rectangles: anchor, quote: quote)?.range == range)
                    }
                }
            }
        }
    }
}

extension ReadrPDFPreservationTests {
    @Test func raisedRunsDoNotIntroduceRowBreaks() {
        for marker in ["127", "יב", "(127)", "[א]", "2"] {
            for rise: CGFloat in [8, 9, 10, 11] {
                var p = Layout()
                p.add("נאמרו", 126, 150)
                let width = CGFloat(marker.count) * 3.6
                for (i, c) in marker.enumerated() {
                    let x = 126 - width + CGFloat(c.isASCII ? i : marker.count - i - 1) * 3.6
                    let box = CGRect(x: x, y: 150 + rise, width: 3.6, height: 6.5)
                    p.glyphs.append(.init(text: String(c), range: NSRange(location: p.source.utf16.count, length: 1),
                                          bounds: box))
                    p.source.append(c)
                }
                let quote = p.source
                p.add(",", 120 - width, 150, "")
                p.add("להלן", 126, 133, "\n")
                let model = p.page
                let anchor = [CGRect(x: 126, y: 150, width: 30, height: 10),
                              CGRect(x: 126 - width, y: 150 + rise, width: width, height: 6.5)]
                let range = NSRange(location: 0, length: quote.utf16.count)
                #expect(model.text.utf8.elementsEqual(p.source.utf8))
                #expect(model.legacyRanges(of: quote) == [range])
                #expect(model.span(rectangles: anchor, quote: quote)?.range == range)
                #expect(model.offset(at: CGPoint(x: 147, y: 138)) == range.length + 2)
            }
        }
    }

    @Test func raisedPrefixCannotMoveIntoPrecedingBodyLine() {
        var p = Layout()
        p.add("מכאן", 170, 160)
        p.add("ואילך", 137, 160)
        p.add("יב", 156, 159, "\n", step: 3.6, height: 6.5)
        p.add("נאמרו", 126, 150, "")
        p.add("הדברים", 86, 150)
        p.add("במקום", 161, 140, "\n")
        #expect(p.page.text.utf8.elementsEqual(p.source.utf8))
    }
}
