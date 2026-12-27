import Foundation
import Testing
@testable import vreader

private final class PDFReplayBundle {}

@Suite("Masked macOS PDFKit captures")
struct ReadrPDFGlyphReplayTests {
    // The authored order from gen.swift. Each word is one contiguous native
    // run. Its offset comes from the baseline, run position and kind sequence
    // in the dump, independently of the Swift ordering algorithm.
    private let lines = [
        "ולעמול ולתקן כמה ימים בכמה פעמים, אלא",
        "הששי כולל הכל ומתקן הכל והבן. עוד טעם",
        "נוסף, היות הששי רומז ליסוד, וזה עיקר וכל",
        "ענין הגלות והגאולה תלוי בו, כי הוא נקרא",
        "גואל (זוה״ק ח״ב קטו:) והיות הלימוד דוקא",
        "בלילה, הוא מטעם שהשכינה שולטת בלילה",
        "משקה של הפרי עצמו. ע״ש. ואין דבריו",
        "מוכרחים, והעיקר כמו שהבאנו מהא״ר",
        "בלילה, דבר כפי עניינו. וכן אמרו רבותינו",
        "בפרקי דרבי אליעזר (פרק מו) וכו׳. עכ״ל.",
        "ומקור דברי רבינו האר״י ז״ל הוא בשער",
        "המצות (פר׳ ואתחנן דל״ה ע״ב) וז״ל: ובליל",
        "ששי תקרא כ״ו פסוקים מן הפרשה עצמה,",
        "אותם שאחרי כ״ו פסוקים ראשונים. אבל",
        "והרא״ש סוברים כן. ע״ש. ומיהו יש לעשות",
        "כמו שכתב מרן, שמערבו מעט מעט, שלא"
    ]
    private let words = [
        [380,374,370,307,302,295,291], [402,397,393,387,329,324,320,312],
        [524,425,412,407,342,338,333,316], [530,430,417,365,361,358,354,349],
        [535,514,460,454,448,441,436], [540,485,481,474,469,464],
        [571,521,509,504,500,495,489], [576,564,560,553,547],
        [32,28,24,17,13,8,0], [70,65,58,53,49,44,39],
        [106,101,95,89,85,81,76], [146,141,134,129,124,118,112],
        [211,206,202,195,164,158,152], [225,219,215,179,171,167],
        [250,243,240,236,230,192,186], [287,282,277,270,266,261,257]
    ]
    private let visual = [
        [288,294,299,302,306,310,316], [320,324,328,331,336,339,344,347],
        [351,356,360,364,368,374,377,381], [385,390,396,404,409,413,416,420],
        [425,430,437,441,447,453,460], [465,471,474,478,485,490],
        [496,501,504,509,514,518,523], [529,537,544,548,555],
        [0,7,11,15,22,26,31], [39,45,50,57,62,66,71],
        [77,83,88,94,100,104,108], [113,119,124,131,136,141,147],
        [153,157,162,166,173,176,182], [188,193,199,203,210,218],
        [222,228,234,237,241,246,248], [254,258,263,268,275,279,284]
    ]

    @Test(arguments: ["words", "visual"])
    func replay(_ mode: String) throws {
        let name = mode + "-glyphs"
        let url = Bundle(for: PDFReplayBundle.self).url(forResource: name, withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Fixtures/PDF/\(name).json")
        let dump = try JSONDecoder().decode(ReadrPDFGlyphDump.self, from: Data(contentsOf: url))
        let masked = dump.replay()
        #expect(masked.source.utf16.count == (mode == "words" ? 584 : 560))
        #expect(dump.characters.filter { $0.kind == "space" && $0.selectionMatches == true }.count
                == (mode == "words" ? 0 : 58))
        let unmatched = dump.characters.filter { $0.selectionMatches == false }
        #expect(unmatched.count == (mode == "words" ? 97 : 15))
        #expect(unmatched.allSatisfy { $0.kind == "newline" && $0.selection == "" && $0.selectionBounds == nil })
        #expect(masked.entries.count == 487)
        var original = Array(masked.source)
        let offsets = mode == "words" ? words : visual
        var expectedOffsets = [Int]()
        for i in lines.indices {
            let tokens = lines[i].split(separator: " ")
            try #require(tokens.count == offsets[i].count)
            for (word, start) in zip(tokens, offsets[i]) {
                for (k, char) in word.enumerated() {
                    let item = dump.characters[start + k]
                    try #require(item.kind == (char.isLetter ? "hebrew" : "punctuation"))
                    let box = try #require(item.selectionBounds)
                    try #require((box[0] > 240) == (i < 8))
                    try #require(abs(box[1] - CGFloat(600 - 16 * (i % 8))) < 3)
                    original[start + k] = char
                    expectedOffsets.append(start + k)
                }
            }
        }
        #expect(Set(expectedOffsets).count == 487)
        let restored = dump.replay(restoring: String(original))
        let right = lines.prefix(8).joined(separator: "\n")
        let expected = right + "\u{2029}" + lines.suffix(8).joined(separator: "\n")
        for model in [masked, restored] {
            #expect(model.entries.map { $0.glyph.range.location } == expectedOffsets)
            #expect(model.sectionBreaks == [right.utf16.count + 1])
            let drag = try #require(model.selection(from: CGPoint(x: 427, y: 555), to: CGPoint(x: 427, y: 523)))
            #expect(drag.range == NSRange(location: 117, length: 81))
            #expect(model.canVerifyDrag(drag))
            #expect(drag.matches(rectangles: [
                CGRect(x: 250, y: 549.456, width: 177.9976, height: 13.404),
                CGRect(x: 250, y: 533.456, width: 178.0014, height: 13.404),
                CGRect(x: 421.4943, y: 517.456, width: 6.5028, height: 13.404)
            ]))
            #expect(model.span(rectangles: drag.rectangles)?.range == drag.range)
        }
        #expect(masked.text == String(expected.map { $0.isWhitespace ? $0 : ($0.isLetter ? "א" : ".") }))
        #expect(restored.text == expected)
        // Replay iOS printed parentheses with the captured Mac geometry.
        let printed = String(original.map { $0 == "(" ? ")" : $0 == ")" ? "(" : $0 })
        let ios = dump.replay(restoring: printed)
        #expect(ios.text.utf8.elementsEqual(expected.utf8))
        #expect(ios.entries.map(\.logical) == restored.entries.map(\.logical))
        for query in ["גואל (זוה״ק ח״ב קטו:) והיות", "(פרק מו)"] {
            let range = (expected as NSString).range(of: query)
            let copy = try #require(ios.selectionSpan(for: range))
            #expect(copy.text == query)
            #expect(ios.canVerifyDrag(copy))
            #expect(ReadrPDFSearchRanges.ranges(of: query, in: ios.text, normalized: true,
                sectionBreaks: ios.sectionBreaks) == [range])
        }
        let selection = restored.selection(from: CGPoint(x: 427, y: 555), to: CGPoint(x: 427, y: 523))
        #expect(selection?.text == lines[3] + "\n" + lines[4] + "\nב")
        let hits = ReadrPDFSearchRanges.ranges(of: "דברי", in: restored.text, normalized: true)
        try #require(hits.count == 2)
        for (i, hit) in hits.enumerated() {
            #expect(hit == NSRange(location: i == 0 ? 262 : 386, length: 4))
            let snippet = ReadrPDFSearchRanges.snippet(in: restored.text, range: hit,
                                                       sectionBreaks: restored.sectionBreaks)
            #expect(snippet.contains(i == 0 ? "ואין דבריו" : "ומקור דברי רבינו"))
            let span = try #require(restored.span(for: hit))
            let native = NSRange(location: i == 0 ? offsets[6][6] : offsets[10][1], length: 4)
            #expect(span.fragments.map(\.range) == [native])
            #expect(masked.ranges(forNative: native) == [hit])
            let box = try #require(span.rectangles.first)
            #expect(abs(box.minX - (i == 0 ? 252.9616 : 177.1058)) < 0.001)
            #expect(abs(box.minY - (i == 0 ? 501.456 : 565.456)) < 0.001)
            #expect(abs(box.height - 13.404) < 0.001)
            #expect(abs(box.maxX - (i == 0 ? 274.63 : 198.7766)) < 0.001)
        }
    }
}

extension ReadrPDFGlyphReplayTests {
    // The older fixed-width layouts exercise exposed gaps. PDFKit also
    // divides an unreported advance between two touching selection boxes.
    @Test func sharedAdvancesNeedIndependentSupport() {
        for scale: CGFloat in [0.6, 1, 2] {
            for shift: CGFloat in [-0.12, 0.2, 0.7] {
                for calibrated in [false, true] {
                    var text = ""
                    var glyphs = [ReadrPDFGlyph]()
                    let tokens = ["שלום", "דבר", "בלילה", "מילה", "בוקר"]
                    let line = tokens.joined(separator: " ")
                    for row in 0..<(calibrated ? 4 : 1) {
                        var right: CGFloat = 250
                        if row > 0 { text += "\n" }
                        for (index, word) in tokens.enumerated() {
                            if index > 0 && row > 0 { text += " "; right -= 2 }
                            for (i, char) in word.enumerated() {
                                let edge = (i == 0 && index > 0) || (i == word.count - 1 && index < tokens.count - 1)
                                let width: CGFloat = (char == "ו" ? 3 : char == "ש" ? 8 : 6)
                                    + (row == 0 && edge ? shift : 0)
                                right -= width
                                let rect = CGRect(x: right * scale, y: CGFloat(100 - row * 16) * scale,
                                                  width: width * scale, height: 12 * scale)
                                glyphs.append(.init(text: String(char), range: NSRange(location: text.utf16.count, length: 1),
                                                    bounds: rect))
                                text.append(char)
                            }
                        }
                    }
                    let page = ReadrPDFPageText(source: text, glyphs: glyphs)
                    #expect(page.text == (calibrated ? Array(repeating: line, count: 4).joined(separator: "\n") : text))
                }
            }
        }
    }
}

extension ReadrPDFGlyphReplayTests {
    @Test func interleavedStripsWithOverlappingJoinsAndSeparateFooter() throws {
        // Native order runs down the left edge of the column first. Inside
        // each glued token the shared seam faces right and overlaps the ink.
        for scale: CGFloat in [0.7, 1, 1.7] {
            for footer in ["", "\nסוף"] {
                var source = ""
                var glyphs = [ReadrPDFGlyph]()
                func put(_ token: String, _ y: CGFloat, _ boxes: [(CGFloat, CGFloat)]) {
                    if !source.isEmpty { source += "\n" }
                    for (letter, box) in zip(token, boxes) {
                        glyphs.append(.init(text: String(letter), range: NSRange(location: source.utf16.count, length: 1),
                            bounds: CGRect(x: box.0 * scale, y: y * scale, width: box.1 * scale, height: 12 * scale)))
                        source.append(letter)
                    }
                }
                for y: CGFloat in [100, 84, 68] {
                    put("שלו.טוב", y, [(22,6),(16,6),(12,7),(6,21),(27,15),(35,5),(29,6)])
                }
                for y: CGFloat in [100, 84, 68] { put("אב", y, [(54,6),(48,6)]) }
                if !footer.isEmpty {
                    put("סוף", 40, [(30,6),(24,6),(18,6)])
                    glyphs.removeLast()
                }
                let page = ReadrPDFPageText(source: source, glyphs: glyphs)
                let body = Array(repeating: "אב טוב שלו.", count: 3).joined(separator: "\n")
                #expect(page.text == body + footer)
                let drag = try #require(page.selection(from: .init(x: 57 * scale, y: 106 * scale),
                                                       to: .init(x: 57 * scale, y: 74 * scale)))
                #expect(drag.text == "אב טוב שלו.\nאב טוב שלו.\nא")
            }
        }
    }

    @Test func uniformWidthChangeInTouchingBoxesIsNotWordSpacing() {
        var page = ReadrPDFLayoutReviewTests.Layout()
        for y: CGFloat in [100, 84, 68] {
            for i in 0..<5 { page.add("שלום", CGFloat(130 - 26 * i), y, i == 0 ? "\n" : " ") }
        }
        let heading = String(repeating: "שלום", count: 5)
        let start = page.glyphs.count
        page.add(heading, 26, 52, "\n", step: 6.4)
        for i in start..<page.glyphs.count {
            let g = page.glyphs[i]
            var box = g.bounds
            box.size.width = 6.4
            page.glyphs[i] = .init(text: g.text, range: g.range, bounds: box)
        }
        #expect(page.page.text.utf8.elementsEqual(page.source.utf8))
    }
}

extension ReadrPDFGlyphReplayTests {
    @Test func unmeasuredPointedEndpointDoesNotVetoOtherSpaces() throws {
        let url = Bundle(for: PDFReplayBundle.self).url(forResource: "visual-glyphs", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Fixtures/PDF/visual-glyphs.json")
        let dump = try JSONDecoder().decode(ReadrPDFGlyphDump.self, from: Data(contentsOf: url))
        var letters = Array(try #require(dump.string))
        for i in lines.indices {
            for (word, start) in zip(lines[i].split(separator: " "), visual[i]) {
                for (k, c) in word.enumerated() { letters[start + k] = c }
            }
        }
        let boxes = dump.replay(restoring: String(letters)).entries.map(\.glyph)
            .sorted { $0.range.location < $1.range.location }
        // Probe the line start and both sides of each missing space.
        // A mark can block that one inference, never displace it into a word.
        let marks = ["\u{05B0}", "\u{05B7}", "\u{05B9}", "\u{05B4}"]
        var probes = [(row: Int, index: Int, expected: String)]()
        for row in lines.indices {
            let mark = marks[row % marks.count]
            probes.append((row, visual[row][0], String(lines[row].prefix(1)) + mark + lines[row].dropFirst()))
            let words = lines[row].split(separator: " ").map(String.init)
            for i in words.indices.dropFirst() {
                let next = visual[row][i]
                guard next == visual[row][i - 1] + words[i - 1].count else { continue }
                for index in [next - 1, next] where letters[index].isLetter {
                    var changed = words
                    var joined = changed[i - 1] + changed[i]
                    let offset = words[i - 1].count + (index == next ? 1 : 0)
                    joined.insert(contentsOf: mark, at: joined.index(joined.startIndex, offsetBy: offset))
                    changed.replaceSubrange((i - 1)...i, with: [joined])
                    probes.append((row, index, changed.joined(separator: " ")))
                }
            }
        }
        for (row, index, line) in probes {
            let mark = marks[row % marks.count]
            var source = ""
            var glyphs = [ReadrPDFGlyph]()
            for (i, letter) in letters.enumerated() {
                let value = String(letter) + (i == index ? mark : "")
                if !letter.isWhitespace {
                    let range = NSRange(location: source.utf16.count, length: value.utf16.count)
                    glyphs.append(.init(text: value, range: range, bounds: boxes[glyphs.count].bounds))
                }
                source += value
            }
            let model = ReadrPDFPageText(source: source, glyphs: glyphs)
            var expected = lines
            expected[row] = line
            let right = expected.prefix(8).joined(separator: "\n")
            #expect(model.sectionBreaks == [right.utf16.count + 1], "row \(row), glyph \(index)")
            let page = right + "\u{2029}" + expected.suffix(8).joined(separator: "\n")
            #expect(model.text.utf8.elementsEqual(page.utf8), "row \(row), glyph \(index)")
        }
    }
}
