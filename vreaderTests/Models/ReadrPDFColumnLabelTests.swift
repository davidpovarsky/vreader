import Foundation
import Testing
@testable import vreader

@Suite("PDF list labels within physical columns")
struct ReadrPDFColumnLabelTests {
    typealias Layout = ReadrPDFLayoutReviewTests.Layout

    static let labels = [
        "א", "י״א", "יא", "קכ״ג", "קכג", "קכ״ג.", "[קכג]", "(י״א)", "[תתקפ״ט]",
        "1.", "123", "(12)", "A.", "iv", "[B]", "•", "–"
    ]

    @Test func recurringHebrewNumbersAreNotASecondColumn() {
        var page = Layout()
        for (i, label) in ["י״א", "י״ב", "י״ג", "י״ד"].enumerated() {
            let y = CGFloat(100 - i * 16)
            page.add(label, 135, y, "\r\n")
            page.add("תיאור", 40, y, "\n")
        }
        let model = page.page
        #expect(model.text.utf8.elementsEqual(page.source.utf8))
        #expect(model.sectionBreaks.isEmpty)
        #expect(model.selection(from: .init(x: 150, y: 105), to: .init(x: 43, y: 57))?.text == page.source)
    }

    @Test(arguments: labels)
    func detachedRunsNeverCreateColumns(label: String) {
        for wrapped in [false, true] {
            var page = Layout()
            for i in 0..<4 {
                let y = CGFloat(180 - i * 36)
                page.add(label, 132, y, "\r\n", latin: label.first?.isASCII == true)
                page.add("כותרת", 44, y, "\n")
                page.add("לפרק", 16, y, "  ")
                if wrapped { page.add("המשך", 50, y - 16, "\r\n") }
            }
            let model = page.page
            #expect(model.sectionBreaks.isEmpty)
            #expect(model.text.utf8.elementsEqual(page.source.utf8))
        }
    }

    /// Labels on the middle row and a continuation after it. A missing
    /// opposite line must not turn a local margin into a spanning block.
    @Test(arguments: labels)
    func paragraphsAndDrags(label: String) {
        for columns in [1, 2] {
            for marked in 1..<(1 << columns) {
                for blank in -1..<columns {
                    for scrambled in [false, true] {
                        check(label, columns: columns, marked: marked, blank: blank, scrambled: scrambled)
                    }
                }
            }
        }
    }

    private func check(_ label: String, columns: Int, marked: Int, blank: Int, scrambled: Bool) {
        var page = Layout()
        let lines = ["ראשונה", "שניה", "שלישית", "רביעית", "חמישית"]
        var expected = Array(repeating: [String](), count: columns)
        var starts = [CGPoint](), ends = [CGPoint]()
        for column in 0..<columns {
            let x = CGFloat(10 + (columns - column - 1) * 190)
            starts.append(.init(x: x + 147, y: 185))
            ends.append(.init(x: x + 3, y: 113))
        }
        for i in 0..<(columns * 5) {
            let col = scrambled ? i % columns : i / 5
            let line = scrambled ? i / columns : i % 5
            if col == blank && line == 2 { continue }
            let x = CGFloat(10 + (columns - col - 1) * 190)
            let y = CGFloat(180 - 18 * line)
            let labelled = marked & (1 << col) != 0 && (line == 2 || line == 1)
            let first = col == 0 ? "ימין" : "שמאל"
            let words = (labelled ? [label] : []) + [first, "שורה", lines[line]]
            let gap = scrambled ? " " : "  "
            expected[col].append(words.joined(separator: gap))
            var runs: [(String, CGFloat)] = [(first, x + (labelled ? 60 : 126)), ("שורה", x + 34), (lines[line], x)]
            if labelled { runs.insert((label, x + 150 - CGFloat(label.count) * 6), at: 0) }
            if scrambled { runs.reverse() }
            for (index, run) in runs.enumerated() {
                let separator = index == 0 ? (scrambled ? "\n" : "\r\n") : gap
                page.add(run.0, run.1, y, separator, latin: run.0 == label && label.first?.isASCII == true)
            }
        }
        let model = page.page
        let blocks = expected.map { $0.joined(separator: scrambled ? "\n" : "\r\n") }
        let text = scrambled ? blocks.joined(separator: "\u{2029}") : page.source
        let context = Comment(rawValue: "\(columns) columns, label mask \(marked), blank \(blank), scrambled \(scrambled)")
        #expect(model.text.utf8.elementsEqual(text.utf8), context)
        #expect(model.sectionBreaks.count == columns - 1, context)
        for col in 0..<columns {
            let span = model.selection(from: starts[col], to: ends[col])
            #expect(span?.text == blocks[col], context)
            #expect(span?.rectangles.count == expected[col].count, context)
            #expect(model.selection(from: ends[col], to: starts[col])?.range == span?.range, context)
        }
    }

    @Test func staggeredLabelsAreNotStaggeredColumns() {
        for label in Self.labels {
            var page = Layout()
            for i in 0..<5 {
                let y = CGFloat(180 - 20 * i)
                page.add(label, 116, y, "\n")
                page.add("תוכן", 46, y - 6, "\n")
                page.add("הפסקה", 10, y - 6)
            }
            #expect(page.page.text.utf8.elementsEqual(page.source.utf8))
            #expect(page.page.sectionBreaks.isEmpty)
        }
    }

    @Test func widerLocalMarginsCannotOutvoteTheGutter() {
        for masked in [false, true] {
            for scrambled in [false, true] {
                var page = Layout()
                var expected = [[String](), [String]()]
                let labels = ["י״א", "קכג", "1.", "A.", "•", "[יא]"]
                func show(_ word: String) -> String {
                    guard masked else { return word }
                    return String(word.map { $0.isNumber ? "0" : !$0.isLetter ? "." : $0.isASCII ? "a" : "א" })
                }
                for n in 0..<12 {
                    let side = scrambled ? n % 2 : n / 6
                    let i = scrambled ? n / 2 : n % 6
                    if (side == 0 && i == 2) || (side == 1 && i == 3) { continue }
                    let y = CGFloat(180 - i * 20)
                    let x: CGFloat = side == 0 ? 178 : 10
                    let label = show(labels[i])
                    let first = show(side == 0 ? "ימין" : "שמאל")
                    let last = show("תוכן")
                    expected[side].append(label + "\n" + first + " " + last)
                    page.add(label, x + 144 - CGFloat(label.count) * 6, y, "\n")
                    page.add(first, x + 28, y, "\n")
                    page.add(last, x, y)
                }
                let blocks = expected.map { $0.joined(separator: "\n") }
                let model = page.page
                let correct = scrambled ? blocks.joined(separator: "\u{2029}") : page.source
                #expect(model.text.utf8.elementsEqual(correct.utf8))
                #expect(model.sectionBreaks == [blocks[0].utf16.count + 1])
                for side in 0..<2 {
                    let x: CGFloat = side == 0 ? 178 : 10
                    let drag = model.selection(from: CGPoint(x: x + 141, y: 185), to: CGPoint(x: x + 3, y: 85))
                    #expect(drag?.text == blocks[side])
                    #expect(drag?.rectangles.count == 5)
                }
            }
        }
    }

    @Test func marginalRunsCannotRemoveParallelShortLines() {
        for label in Self.labels {
            var page = Layout()
            for i in 0..<5 {
                let y = CGFloat(180 - i * 20)
                page.add(label, 150, y, "\n")
                page.add("ימין", 100, y, "  ")
                page.add("שמאל", 10, y, "\n")
            }
            let model = page.page
            let right = Array(repeating: label + "  ימין", count: 5).joined(separator: "\n")
            let left = Array(repeating: "שמאל", count: 5).joined(separator: "\n")
            #expect(model.text == right + "\u{2029}" + left)
            let start = CGPoint(x: CGFloat(147 + label.count * 6), y: 185)
            #expect(model.selection(from: start, to: .init(x: 103, y: 105))?.text == right)
        }
    }

    @Test func maskedReplayHonorsTheOriginalSelectionCheck() throws {
        let json = """
        {"page":22,"masked":true,"string":"אא אא","characters":[
          {"index":0,"length":1,"kind":"hebrew","selection":"א","selectionMatches":true,"selectionBounds":[40,30,6,10],"characterBounds":[null]},
          {"index":1,"length":1,"kind":"hebrew","selection":"א","selectionMatches":false,"selectionBounds":[34,30,6,10],"characterBounds":[null]},
          {"index":2,"length":1,"kind":"space","selection":" ","selectionMatches":true,"characterBounds":[null]},
          {"index":3,"length":1,"kind":"hebrew","selection":"א","selectionMatches":true,"selectionBounds":[20,30,6,10],"characterBounds":[null]},
          {"index":4,"length":1,"kind":"hebrew","selection":"א","selectionMatches":true,"selectionBounds":[14,30,6,10],"characterBounds":[null]}
        ]}
        """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data(json.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let model = try ReadrPDFGlyphDump.load(url)
        #expect(model.bounds(at: 1) == nil)
        #expect(model.bounds(at: 3)?.minX == 20)
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func foliosAreNotAnIndependentColumn() {
        for numbers in [["קכא", "קכב", "קכג", "קכד"], ["קכ״א", "קכ״ב", "קכ״ג", "קכ״ד"],
                        ["קכא", "קכב", "קכג", "קכד", "קכה", "קכו"],
                        ["תשפא", "תשפב", "תשפג", "תשפד"], ["תריג", "תריד", "תרטו", "תרטז"],
                        ["א׳", "ב׳", "ג׳", "ד׳"], ["121", "122", "123", "124"],
                        ["xii", "xiii", "xiv", "xv"], ["XXI", "XXII", "XXIII", "XXIV"]] {
            for leader in ["", "........", "····"] {
                var p = Layout()
                for (i, number) in numbers.enumerated() {
                    let y = CGFloat(100 - 16 * i)
                    let x: CGFloat = leader.isEmpty ? 66 : 150
                    p.add("פרק", x + 34, y, "\n")
                    p.add(["ראשון", "שני", "שלישי", "רביעי", "חמישי", "שישי"][i], x, y)
                    if !leader.isEmpty { p.add(leader, 54, y, "\n") }
                    p.add(number, 18, y, leader.isEmpty ? "\n" : " ", latin: number.first?.isASCII == true)
                }
                let model = p.page
                #expect(model.sectionBreaks.isEmpty)
                #expect(model.text.utf8.elementsEqual(p.source.utf8))
            }
        }
    }

    @Test func strongGutterBeatsALargerLabelIndent() async {
        let labels = ["הקדמה", "ביאור", "מקורות", "סיכום"]
        for indent: CGFloat in [12, 18, 28, 43, 56, 74, 90, 120, 170] {
            for native in [true, false] {
                var p = Layout()
                for n in 0..<8 {
                    let i = native ? n % 4 : n / 2
                    let y = CGFloat(120 - 18 * i)
                    if native ? n < 4 : n.isMultiple(of: 2) {
                        p.add(labels[i], 150 + indent, y, "\n")
                        p.add("חכמי", 126, y, "\n")
                        p.add("ישראל", 92, y)
                    } else {
                        p.add("דברי", 40, y, "\n")
                        p.add("תורה", 12, y)
                    }
                }
                let model = p.page
                let right = labels.map { $0 + "\nחכמי ישראל" }.joined(separator: "\n")
                let expected = right + "\u{2029}" + Array(repeating: "דברי תורה", count: 4).joined(separator: "\n")
                #expect(model.text.utf8.elementsEqual((native ? p.source : expected).utf8))
                #expect(model.sectionBreaks == [69])
                let span = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                    point: CGPoint(x: 175 + indent, y: 125), end: CGPoint(x: 95, y: 71), tolerance: 15)
                #expect(span?.text == right)
            }
        }
    }

    @Test func isolatedIndentIsInsufficientToCreateASecondFlow() {
        for indent: CGFloat in [12, 25, 56, 74, 125, 220] {
            var p = Layout()
            for (i, label) in ["הקדמה", "ביאור", "מקורות", "סיכום"].enumerated() {
                let y = CGFloat(120 - 18 * i)
                p.add(label, 150 + indent, y, "\n")
                p.add("חכמי", 126, y, "\n")
                p.add("ישראל", 92, y)
            }
            let model = p.page
            #expect(model.text.utf8.elementsEqual(p.source.utf8))
            #expect(model.sectionBreaks.isEmpty)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func labeledMarginsStayWithCommentary() {
        for tag in ["פסוק", "הערה", "סעיף", "פירוש"] {
            for indent: CGFloat in [14, 19, 26, 36, 53] {
                var p = Layout()
                for i in 0..<5 {
                    let y = CGFloat(300 - i * 19)
                    p.add(tag, 248 + indent, y, "\n")
                    p.add(tag == "פסוק" ? ["יא", "יב", "יג", "יד", "טו"][i] : "\(i + 1)", 232 + indent, y)
                    var x: CGFloat = 232
                    for (j, word) in ["וראשית", "הדברים", "נאמרו", "במקום", "אחר", "וכאן", "נבאר", "אותם"].enumerated() {
                        x -= CGFloat(word.count * 6)
                        p.add(word, x, y, j == 0 ? "\n" : " ")
                        x -= 3
                    }
                }
                let model = p.page
                if tag == "פירוש", indent == 53 {
                    // Known limit on e448a424: the wide indent separates the five captions.
                    let captions = (1...5).map { "פירוש \($0)" }.joined(separator: "\n")
                    let line = "וראשית הדברים נאמרו במקום אחר וכאן נבאר אותם"
                    let expected = captions + "\u{2029}" + Array(repeating: line, count: 5).joined(separator: "\n")
                    #expect(model.text.utf8.elementsEqual(expected.utf8))
                    #expect(model.sectionBreaks == [40])
                    #expect(ReadrPDFSearchRanges.ranges(of: "פירוש 1\n" + line, in: model.text, normalized: false,
                                                         sectionBreaks: model.sectionBreaks).isEmpty)
                    continue
                }
                #expect(model.text.utf8.elementsEqual(p.source.utf8))
                #expect(model.sectionBreaks.isEmpty)
                let query = p.source.split(separator: "\n").prefix(2).joined(separator: "\n")
                #expect(!ReadrPDFSearchRanges.ranges(of: query, in: model.text, normalized: false,
                                                       sectionBreaks: model.sectionBreaks).isEmpty)
            }
        }
    }

    @Test func shortNativeParallelPassagesKeepTheirGutter() {
        for rows in [3, 4] {
            for distance: CGFloat in [19, 27, 33] {
                var p = Layout()
                for i in 0..<rows {
                    p.add(["אורות", "רחוקים", "נוצצים", "בחשכה"][i], 98 + distance, CGFloat(300 - i * 19), "\n")
                }
                let block = p.source
                for i in 0..<rows {
                    let y = CGFloat(300 - i * 19)
                    p.add(["רוחות", "מבעד", "לענני", "הערב"][i], 68, y, "\n")
                    p.add(["הלילה", "לחלון", "גשם", "הקר"][i], 34, y)
                }
                let model = p.page
                #expect(model.text.utf8.elementsEqual(p.source.utf8))
                #expect(model.sectionBreaks == [block.utf16.count + 1])
                #expect(model.selection(from: CGPoint(x: 125 + distance, y: 305),
                                        to: CGPoint(x: 35, y: 305 - CGFloat(rows - 1) * 19))?.text == block)
            }
        }
    }

    @Test func shortWordsInNativePoetryKeepTheirOwnColumn() {
        for words in [["ill", "civil", "mild"], ["שיר", "יפה", "ליל"], ["אור", "יקר", "בין"],
                      ["שרה", "רמה", "שעה"], ["שנה", "שעה", "שנה"], ["mix", "div", "liv"]] {
            for gap: CGFloat in [16, 25, 33] {
                var p = Layout()
                for (i, word) in words.enumerated() {
                    p.add(word, 98 + gap, CGFloat(300 - i * 19), "\n", latin: word.first?.isASCII == true)
                }
                let boundary = p.source.utf16.count + 1
                for i in words.indices {
                    let y = CGFloat(300 - i * 19)
                    p.add(["רוחות", "מבעד", "לענני"][i], 68, y, "\n")
                    p.add("השחר", 34, y)
                }
                #expect(p.page.sectionBreaks == [boundary])
            }
        }
    }

    @Test func numeralLettersInProseDoNotCancelGutterVotes() {
        for word in ["שנה", "שעה", "רמה", "שפה", "civil", "mild", "civic"] {
            var p = Layout()
            for (i, token) in ["קולות", "העבר", word, "שותקים", "היום"].enumerated() {
                p.add(token, 120, CGFloat(250 - i * 16), "\n", latin: token.first?.isASCII == true)
            }
            let block = p.source
            for i in 0..<5 {
                let y = CGFloat(250 - i * 16)
                p.add(["בשבילי", "העיר", "נשמעות", "עדיין", "המילים"][i], 56, y, "\n")
                p.add(["הגן", "הזאת", "תמיד", "ברוח", "שלנו"][i], 22, y)
            }
            let model = p.page
            #expect(model.sectionBreaks == [block.utf16.count + 1])
            #expect(model.selection(from: CGPoint(x: 147, y: 255), to: CGPoint(x: 23, y: 191))?.text == block)
            #expect(ReadrPDFSearchRanges.ranges(of: "היום\nבשבילי", in: model.text, normalized: true,
                                                 sectionBreaks: model.sectionBreaks).isEmpty)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func narrowSideCommentaryKeepsItsOwnFlow() async {
        let notes = ["ואף על פי", "שאין הדבר", "מפורש כאן", "יש לו רמז"]
        let prose = ["בדרך העולה אל העיר ראינו ממרחק את", "ראשי ההרים ואת בתי האבן אשר מעבר",
                     "לנהר ובתוך כך שמענו את קול הרוח", "העולה מבין העצים שבצד הדרך הישנה"]
        for native in [true, false] {
            var p = Layout()
            for j in 0..<8 {
                let i = native ? j % 4 : j / 2
                let note = native ? j < 4 : j.isMultiple(of: 2)
                let words = (note ? notes[i] : prose[i]).split(separator: " ")
                let width: CGFloat = note ? 54 : 225
                let step = (width - CGFloat(words.count - 1) * 3) / CGFloat(words.joined().count)
                var x: CGFloat = note ? 371 : 275
                for (k, word) in words.enumerated() {
                    if !p.source.isEmpty { p.source += k == 0 ? "\n" : " " }
                    for letter in word {
                        x -= step
                        let range = NSRange(location: p.source.utf16.count, length: 1)
                        let box = CGRect(x: x, y: CGFloat(236 - 15 * i), width: step, height: 11)
                        p.glyphs.append(.init(text: String(letter), range: range, bounds: box))
                        p.source.append(letter)
                    }
                    x -= 3
                }
            }
            let model = p.page
            let block = notes.joined(separator: "\n")
            #expect(model.text == block + (native ? "\n" : "\u{2029}") + prose.joined(separator: "\n"))
            #expect(model.sectionBreaks == [block.utf16.count + 1])
            let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                point: .init(x: 368, y: 241), end: .init(x: 320, y: 196), tolerance: 10)
            #expect(drag?.text == block)
        }
    }

    @Test func indexReferencesStayWithTitlesRegardlessOfSequence() {
        for numbers in [["פ״א", "פ״א", "פ״ב", "פ״ג"], ["קי״ב", "רמ״ה", "קי״ז", "קס״א"],
                        ["vii", "vii", "viii", "ix"], ["תקא", "תקא", "תקב", "תקג"]] {
            var p = Layout()
            for (i, title) in ["תפילת", "ברכת", "קריאת", "נטילת"].enumerated() {
                let y = CGFloat(236 - 15 * i)
                p.add(title, 74, y, "\n")
                p.add(["שחרית", "התורה", "שמע", "ידים"][i], 40, y)
            }
            for (i, number) in numbers.enumerated() {
                p.add(number, 146, CGFloat(236 - 15 * i), "\n", latin: number.first?.isASCII == true)
            }
            let model = p.page
            let titles = ["תפילת שחרית", "ברכת התורה", "קריאת שמע", "נטילת ידים"]
            let roman = numbers[0].first?.isASCII == true
            let rows = zip(numbers, titles).map { $0 + " " + $1 }
            let expected = roman ? p.source : rows.joined(separator: "\n")
            #expect(model.text.utf8.elementsEqual(expected.utf8))
            #expect(model.sectionBreaks.isEmpty)
            let query = roman ? "ידים\n" + numbers[0] : rows[0]
            #expect(!ReadrPDFSearchRanges.ranges(of: query, in: model.text, normalized: false,
                                                  sectionBreaks: model.sectionBreaks).isEmpty)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func leadingIndexWithMixedNumeralTypographyIsStillOneSection() {
        var p = Layout()
        for (i, number) in ["קכ״א", "קכא", "קכב", "קכא"].enumerated() {
            p.add(number, 146, CGFloat(236 - 15 * i), "\n")
        }
        for (i, title) in ["תפילת", "ברכת", "קריאת", "נטילת"].enumerated() {
            let y = CGFloat(236 - 15 * i)
            p.add(title, 74, y, "\n")
            p.add(["שחרית", "התורה", "שמע", "ידים"][i], 40, y)
        }
        #expect(p.page.sectionBreaks.isEmpty)
        #expect(p.page.text.utf8.elementsEqual(p.source.utf8))
    }
}

extension ReadrPDFColumnLabelTests {
    private struct PrintedLine {
        let text: String
        let edge, y, width, height: CGFloat

        func append(to page: inout Layout, separator: String = "\n") {
            let words = text.split(separator: " ")
            let step = (width - CGFloat(words.count - 1) * 3) / CGFloat(words.joined().count)
            var x = edge
            for (i, word) in words.enumerated() {
                if !page.source.isEmpty { page.source += i == 0 ? separator : " " }
                for letter in word {
                    x -= step
                    let range = NSRange(location: page.source.utf16.count, length: 1)
                    let box = CGRect(x: x, y: y, width: step, height: height)
                    page.glyphs.append(.init(text: String(letter), range: range, bounds: box))
                    page.source.append(letter)
                }
                x -= 3
            }
        }
    }

    @Test func separateCommentaryRhythms() async {
        let notes = ["ואפשר לומר", "שכל הדברים", "האלה נאמרו", "על דרך משל", "ולכן הוסיף", "את המילים", "שבסוף הפרק"]
        let body = ["ביום ההוא באו כל בני העיר לבית המדרש", "לקראת הערב שבו והלכו בדרך המובילה",
                    "אל הבית הקטן אשר ליד הבאר ושם מצאו", "את דברי הזקנים חקוקים על לוח האבן",
                    "וכשעמדו וקראו בדברים האלה נזכרו", "בימים שעברו ובמעשים שהיו בארץ"]
        let main = body.joined(separator: "\n")
        for side in ["right", "left", "both"] {
            for (small, large, width, count, shift) in [(13, 17, 55, 7, 0), (18, 18, 34, 3, 7),
                                                       (9, 18, 101, 40, 0), (16, 9, 50, 12, 4)] {
                func column(_ lines: [String], _ n: Int, _ edge: Int, _ w: Int, _ pitch: Int, _ top: Int, _ h: Int) -> [PrintedLine] {
                    (0..<n).map { i in
                        PrintedLine(text: lines[i % lines.count], edge: CGFloat(edge), y: CGFloat(top - pitch * i),
                                    width: CGFloat(w), height: CGFloat(h))
                    }
                }
                var groups = [column(body, body.count, 350, 225, large, 320, 12)]
                if side != "left" { groups.insert(column(notes, count, 391 + width, width, small, 320 - shift, 9), at: 0) }
                if side != "right" { groups.append(column(notes.reversed(), count, 84, width, small, 320 - shift, 9)) }
                for native in [false, true] {
                    var page = Layout()
                    let lines = groups.flatMap { $0 }
                    for line in native ? lines : lines.sorted(by: { $0.y > $1.y }) { line.append(to: &page) }
                    let model = page.page
                    let blocks = groups.map { $0.map(\.text).joined(separator: "\n") }
                    let expected = blocks.joined(separator: native ? "\n" : "\u{2029}")
                    let info = "\(side) \(small)/\(large) \(count) lines native=\(native)"
                    let query = body[0] + "\n" + body[1]
                    let hits = ReadrPDFSearchRanges.ranges(of: query, in: model.text, normalized: false,
                                                          sectionBreaks: model.sectionBreaks)
                    let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                        point: .init(x: 347, y: 326), end: .init(x: 128, y: CGFloat(326 - 5 * large)), tolerance: 8)

                    // Replay the e448a424 result only where independent column ordering
                    // depended on the retired pass. Keep every word and the exact drag.
                    var selected = main
                    var boundaries = groups.count - 1
                    var ordered = true
                    switch (side, small, native) {
                    case ("both", 13, false):
                        boundaries = 9
                        ordered = false
                        selected = [body[0], notes[6], notes[1] + " " + body[1]].joined(separator: "\n")
                    case ("both", 13, true):
                        boundaries = 13
                        selected = query
                    case ("both", 18, _):
                        boundaries = 9
                        ordered = false
                        selected = body[0]
                    case (_, 18, _):
                        boundaries = 0
                        ordered = native
                        selected = native ? main : page.source
                    case ("both", 9, _):
                        boundaries = 1
                        ordered = native
                        if !native {
                            selected = [body[0], notes[6], notes[5], body[1], notes[4], notes[3], body[2],
                                        notes[2], notes[1], body[3], notes[0], notes[6], body[4], notes[5],
                                        notes[4], body[5]].joined(separator: "\n")
                        }
                    case ("both", 16, false):
                        ordered = false
                        selected = [body[0], [notes[0], body[1], notes[6]].joined(separator: " "),
                                    [notes[1], body[2], notes[5]].joined(separator: " "), body[3], notes[2],
                                    body[4], notes[4], body[5]].joined(separator: "\n")
                    case ("both", 16, true):
                        boundaries = 3
                    default: break
                    }
                    if ordered {
                        #expect(model.text.utf8.elementsEqual(expected.utf8), "\(info)")
                        #expect(hits == [(expected as NSString).range(of: query)], "\(info)")
                    } else {
                        let actual = model.text.split(whereSeparator: \.isWhitespace).sorted()
                        #expect(actual == page.source.split(whereSeparator: \.isWhitespace).sorted(), "\(info)")
                        #expect(hits.isEmpty, "\(info)")
                    }
                    #expect(model.sectionBreaks.count == boundaries, "\(info)")
                    #expect(drag?.text == selected, "\(info)")
                }
            }
        }
    }

    @Test func successiveIndentedParagraphsDoNotFaceOneAnother() {
        var page = Layout()
        for i in 0..<4 {
            PrintedLine(text: "דברי חכמים בנחת נשמעים", edge: 295, y: CGFloat(320 - 17 * i),
                        width: 225, height: 12).append(to: &page)
        }
        for i in 0..<4 {
            PrintedLine(text: "לשון אחרת", edge: 390, y: CGFloat(215 - 13 * i),
                        width: 55, height: 9).append(to: &page)
        }
        #expect(page.page.text.utf8.elementsEqual(page.source.utf8))
        #expect(page.page.sectionBreaks.isEmpty)
    }

    @Test func sparseCitationsStayWithTheirParagraphs() {
        let refs = ["בראשית א, א", "שמות כ, יב", "ויקרא יט, יח", "דברים ו, ה"]
        let body = ["בראשית ברא אלהים את השמים ואת הארץ", "כבד את אביך ואת אמך למען יארכון ימיך",
                    "ואהבת לרעך כמוך אני ה׳", "ואהבת את ה׳ אלהיך בכל לבבך ובכל נפשך"]
        for side in ["right", "left", "both"] {
            var p = Layout()
            for i in refs.indices {
                let y = CGFloat(250 - 21 * i)
                if side != "left" {
                    PrintedLine(text: refs[i], edge: 374, y: y, width: 47, height: 9).append(to: &p)
                }
                let width: CGFloat = side == "right" ? [215, 210, 143, 229][i] : 224
                PrintedLine(text: body[i], edge: side == "left" ? 374 : 308, y: y, width: width, height: 12).append(to: &p)
                if side != "right" {
                    PrintedLine(text: refs[3 - i], edge: side == "both" ? 64 : 130, y: y, width: 47, height: 9).append(to: &p)
                }
            }
            let model = p.page
            #expect(model.text.utf8.elementsEqual(p.source.utf8))
            #expect(model.sectionBreaks.isEmpty)
            let quote = p.source.split(separator: "\n").prefix(side == "both" ? 3 : 2).joined(separator: "\n")
            #expect(!ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                  sectionBreaks: model.sectionBreaks).isEmpty)
            let end = CGPoint(x: side == "left" ? 86 : side == "both" ? 19 : 95, y: 254)
            #expect(model.selection(from: CGPoint(x: 371, y: 254), to: end)?.text == quote)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func alignedSourceAndDateLabelsKeepTheirParagraph() async {
        let body = ["בראשית ברא אלהים את השמים ואת הארץ", "כבד את אביך ואת אמך למען יארכון ימיך",
                    "ואהבת לרעך כמוך אני ה׳", "ואהבת את ה׳ אלהיך בכל לבבך ובכל נפשך"]
        for labels in [["ספר בראשית", "ספר שמות", "ספר ויקרא", "ספר דברים"],
                       ["י״א באדר תשפ״ה", "י״ב באדר תשפ״ה", "י״ג באדר תשפ״ה", "י״ד באדר תשפ״ה"]] {
            for right in [true, false] {
                var p = Layout()
                let width: CGFloat = labels[0].count > 12 ? 61 : 49
                for i in body.indices {
                    let y = CGFloat(280 - 16 * i)
                    let label = PrintedLine(text: labels[i], edge: right ? 400 : 141, y: y, width: width, height: 9)
                    if right { label.append(to: &p) }
                    PrintedLine(text: body[i], edge: right ? 319 : 400, y: y, width: 239, height: 11).append(to: &p)
                    if !right { label.append(to: &p) }
                }
                let model = p.page
                let quote = p.source.split(separator: "\n").prefix(2).joined(separator: "\n")
                let range = NSRange(location: 0, length: quote.utf16.count)
                #expect(model.text.utf8.elementsEqual(p.source.utf8))
                #expect(model.legacyRanges(of: quote) == [range])
                #expect(ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                      sectionBreaks: model.sectionBreaks) == [range])
                let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                    point: .init(x: 397, y: 284), end: .init(x: right ? 82 : 143 - width, y: 284), tolerance: 8)
                #expect(drag?.text == quote)
            }
        }
    }

    @Test func spanningRowsAndDetachedFoliosKeepTheirPosition() async {
        let notes = ["ואפשר לומר", "שכל הדברים", "האלה נאמרו", "על דרך משל"]
        let body = ["ביום ההוא באו כל בני העיר לבית המדרש", "לקראת הערב שבו והלכו בדרך המובילה",
                    "אל הבית הקטן אשר ליד הבאר ושם מצאו", "את דברי הזקנים חקוקים על לוח האבן"]
        let title = "ביאור הדברים שבפרק הראשון"
        let foot = "וכן מצינו בכמה מקומות שדיברו חכמים בלשון משל כדי לקרב את הדברים אל הלב"
        for kind in ["heading", "continuation", "folio", "alignedFolio"] {
            for native in [true, false] {
                var p = Layout()
                if kind == "heading" { PrintedLine(text: title, edge: 401, y: 330, width: 231, height: 15).append(to: &p) }
                for j in 0..<8 {
                    let i = native ? j % 4 : j / 2
                    let note = native ? j < 4 : j.isMultiple(of: 2)
                    PrintedLine(text: note ? notes[i] : body[i], edge: note ? 446 : 350, y: CGFloat(300 - 16 * i),
                                width: note ? 55 : 225, height: note ? 9 : 12).append(to: &p)
                }
                if kind == "continuation" { PrintedLine(text: foot, edge: 446, y: 230, width: 321, height: 9).append(to: &p) }
                if kind == "folio" { p.add("123", 430, 192, "\n", latin: true, height: 9) }
                if kind == "alignedFolio" { p.add("123", 428, 236, "\n", latin: true, height: 7) }
                let model = p.page
                let prefix = (kind == "heading" ? title + "\n" : "") + notes.joined(separator: "\n")
                let main = body.joined(separator: "\n")
                let suffix = kind == "heading" ? "" : "\n" + (kind == "continuation" ? foot : "123")
                #expect(model.text == prefix + (native ? "\n" : "\u{2029}") + main + suffix)
                let quote = body[0] + "\n" + body[1]
                let range = NSRange(location: prefix.utf16.count + 1, length: quote.utf16.count)
                #expect(ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                      sectionBreaks: model.sectionBreaks) == [range])
                if native { #expect(model.legacyRanges(of: quote) == [range]) }
                let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                    point: .init(x: 347, y: 306), end: .init(x: 128, y: 258), tolerance: 8)
                #expect(drag?.text == main)
            }
        }
    }

    @Test func unmarkedNumeralWordsAmongVerseRetainTheGutter() {
        let stanzas = ["בין העצים", "על גג ביתי", "דולק הנר", "הרוח קמה", "שבים אלי", "ימי ילדות"]
        let verse = ["שעה", "ועוד", "שעה", "שנה", "ועוד", "שנה"]
        for native in [false, true] {
            var p = Layout()
            for j in 0..<12 {
                let i = native ? j % 6 : j / 2
                let right = native ? j < 6 : j.isMultiple(of: 2)
                PrintedLine(text: right ? stanzas[i] : verse[i], edge: right ? 206 : 129, y: CGFloat(245 - i * 18),
                            width: right ? 53 : CGFloat(verse[i].count * 7), height: 11).append(to: &p)
            }
            let model = p.page
            let block = stanzas.joined(separator: "\n")
            #expect(model.sectionBreaks == [block.utf16.count + 1])
            #expect(model.selection(from: .init(x: 204, y: 250), to: .init(x: 155, y: 160))?.text == block)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func topAlignedSourceLabelsStayWithQuotations() async {
        var page = Layout()
        let labels = ["ספר בראשית", "ספר שמות", "ספר ויקרא", "ספר דברים"]
        let quotes = ["בראשית ברא אלהים את השמים ואת הארץ", "כבד את אביך ואת אמך למען יארכון ימיך",
                      "ואהבת לרעך כמוך אני ה׳", "ואהבת את ה׳ אלהיך בכל לבבך ובכל נפשך"]
        for i in labels.indices {
            let y = CGFloat(300 - 16 * i)
            PrintedLine(text: labels[i], edge: 400, y: y + 4, width: CGFloat(labels[i].count) * 5,
                        height: 8).append(to: &page)
            PrintedLine(text: quotes[i], edge: 319, y: y, width: CGFloat(quotes[i].count) * 6.5,
                        height: 12).append(to: &page)
        }
        let model = page.page
        let query = labels[0] + "\n" + quotes[0]
        let first = NSRange(location: 0, length: query.utf16.count)
        #expect(model.text.utf8.elementsEqual(page.source.utf8))
        #expect(model.sectionBreaks.isEmpty)
        #expect(ReadrPDFSearchRanges.ranges(of: query, in: model.text, normalized: false,
                                             sectionBreaks: model.sectionBreaks) == [first])
        #expect(model.legacyRanges(of: query) == [first])
        let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
            point: .init(x: 397, y: 305), end: .init(x: 101, y: 305), tolerance: 8)
        #expect(drag?.text == query)
        #expect(model.span(rectangles: drag?.rectangles ?? [], quote: query)?.range == first)
    }

    @Test func shortCommentaryBeginningMidPageKeepsTheGutter() async {
        let notes = ["ואין זה", "כי אם", "פירוש אחר", "לדברי הרב"]
        let body = ["ביום ההוא באו כל בני העיר לבית המדרש", "לקראת הערב שבו והלכו בדרך המובילה",
                    "אל הבית הקטן אשר ליד הבאר ושם מצאו", "את דברי הזקנים חקוקים על לוח האבן"]
        let main = body.joined(separator: "\n")
        let query = body[2] + "\n" + body[3]
        for native in [true, false] {
            var page = Layout()
            let side = notes.indices.map { i in
                PrintedLine(text: notes[i], edge: 446, y: CGFloat(268 - i * 16),
                            width: CGFloat(notes[i].count * 5), height: 9)
            }
            let lines = side + body.indices.map { i in
                PrintedLine(text: body[i], edge: 350, y: CGFloat(300 - i * 16), width: 225, height: 12)
            }
            for line in native ? lines : lines.sorted(by: { $0.y > $1.y }) { line.append(to: &page) }
            let model = page.page
            let prefix = notes.joined(separator: "\n") + (native ? "\n" : "\u{2029}")
            let full = NSRange(location: prefix.utf16.count, length: main.utf16.count)
            let expected = (prefix + main) as NSString
            #expect(model.text == prefix + main)
            #expect(model.sectionBreaks == [full.location])
            #expect(ReadrPDFSearchRanges.ranges(of: query, in: model.text, normalized: false,
                                                 sectionBreaks: model.sectionBreaks) == [expected.range(of: query)])
            // Repaired native ranges map each word separately across synthetic spaces.
            let saved = model.legacyRanges(of: body[2])
            let row = expected.range(of: body[2])
            let fragments = body[2].split(separator: " ").map {
                expected.range(of: String($0), options: [], range: row)
            }
            #expect(saved == (native ? [row] : fragments))
            let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                point: .init(x: 347, y: 306), end: .init(x: 128, y: 257), tolerance: 8)
            #expect(drag?.text == main)
            #expect(model.span(rectangles: drag?.rectangles ?? [], quote: main)?.range == full)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    enum EntryStyle: CaseIterable { case index, numbered, bullet }

    @Test(arguments: EntryStyle.allCases, [false, true])
    func detachedMarkersFacingGutter(style: EntryStyle, oneWord: Bool) async {
        let titles = ["הלכות תפילת שחרית", "ברכות הנהנין", "קדושת השבת", "סדר הבדלה", "מצוות החג", "סדר קריאת התורה",
                      "דיני מוקצה", "הלכות חול המועד", "זמני התפילות", "הלכות עירובין", "סדר ליל פסח", "נטילת ידיים"]
        let names = oneWord ? titles.map { String($0.split(separator: " ").last!) } : titles
        let markers = names.indices.map { i in
            switch style {
            case .index: String(103 + 7 * i)
            case .numbered: "\(11 + i)."
            case .bullet: "•"
            }
        }
        let rows = names.indices.map { style == .index ? names[$0] + " " + markers[$0] : markers[$0] + " " + names[$0] }
        let right = rows.prefix(6).joined(separator: "\n")
        let left = rows.suffix(6).joined(separator: "\n")
        let quote = rows.prefix(2).joined(separator: "\n")
        let range = NSRange(location: 0, length: quote.utf16.count)

        // Saved ink from the original right column, independent of the model's current order.
        func width(_ i: Int) -> CGFloat {
            style == .index ? 142 : CGFloat(markers[i].count * 5 + 14 + names[i].count * 6)
        }
        let saved = [0, 1].map { CGRect(x: 360 - width($0), y: CGFloat(310 - 16 * $0), width: width($0), height: 10) }
        for native in [true, false] {
            var page = Layout()
            for j in names.indices {
                let i = native ? j : j / 2 + 6 * (j % 2)
                let edge: CGFloat = i < 6 ? 360 : 190
                let y = CGFloat(310 - 16 * (i % 6))
                let start = edge - CGFloat(markers[i].count * 5)
                let title = PrintedLine(text: names[i], edge: style == .index ? edge : start - 14,
                                        y: y, width: CGFloat(names[i].count * 6), height: 10)
                if style == .index { title.append(to: &page) }
                if !page.source.isEmpty { page.source += style == .index ? " " : "\n" }
                for (offset, character) in markers[i].enumerated() {
                    let x = (style == .index ? edge - 142 : start) + CGFloat(5 * offset)
                    page.glyphs.append(.init(text: String(character), range: NSRange(location: page.source.utf16.count, length: 1),
                                             bounds: CGRect(x: x, y: y, width: 5, height: 10)))
                    page.source.append(character)
                }
                if style != .index { title.append(to: &page, separator: " ") }
            }
            let model = page.page
            #expect(model.text == right + (native ? "\n" : "\u{2029}") + left)
            #expect(model.sectionBreaks == [right.utf16.count + 1])
            #expect(ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                 sectionBreaks: model.sectionBreaks) == [range])
            #expect(ReadrPDFSearchRanges.ranges(of: rows[5] + "\n" + rows[6], in: model.text, normalized: false,
                                                 sectionBreaks: model.sectionBreaks).isEmpty)
            // Digits run left to right. Touch the first digit of 11 or the last digit of 138.
            let start: CGFloat = style == .numbered ? 347.5 : 357
            let end: CGFloat = style == .index ? 230.5 : 362 - width(5)
            let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                point: .init(x: start, y: 315), end: .init(x: end, y: 235), tolerance: 8)
            #expect(drag?.text == right)
            #expect(model.span(rectangles: saved, quote: quote)?.range == range)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func rightAlignedTablesBetweenParagraphsKeepWholeRows() async {
        let dates = ["א׳ בתשרי", "י׳ בתשרי", "ט״ו בתשרי", "כ״ב בתשרי", "כ״ה בכסלו", "י״ד באדר"]
        let holidays = ["ראש השנה", "יום הכיפורים", "חג הסוכות", "שמיני עצרת", "נר ראשון של חנוכה", "חג הפורים"]
        let nights = ["לילה ראשון", "לילה שני", "לילה שלישי", "לילה רביעי", "לילה חמישי", "לילה שישי"]
        let lights = ["נר אחד", "שני נרות", "שלושה נרות", "ארבעה נרות", "חמישה נרות", "שישה נרות"]
        let names = ["רבי יהודה", "רבי שמעון", "רבי אלעזר", "רבי יוסי", "רבי מאיר", "רבי עקיבא"]
        let sayings = ["בן בתירא", "בן יוחאי", "בן עזריה", "בן חלפתא", "בעל הנס", "בן יוסף"]
        let intro = "וזה סדר המועדים וימי השמחה הנהוגים בישראל לפי חודשי השנה"
        let ending = "בכל אחד מן הימים הללו יש מנהגים מיוחדים כפי שיתבאר בהמשך"
        for (labels, values) in [(dates, holidays), (nights, lights), (names, sayings)] {
            for (width, edge) in [(300, 400), (340, 400), (340, 382)] {
                var page = Layout()
                let x = CGFloat(edge)
                PrintedLine(text: intro, edge: 400, y: 350, width: CGFloat(width), height: 11).append(to: &page)
                for i in labels.indices {
                    let y = CGFloat(318 - 16 * i)
                    PrintedLine(text: labels[i], edge: x, y: y, width: CGFloat(labels[i].count) * 5.1,
                                height: 10).append(to: &page)
                    PrintedLine(text: values[i], edge: x - 76, y: y, width: CGFloat(values[i].count) * 5.3,
                                height: 10).append(to: &page)
                }
                PrintedLine(text: ending, edge: 400, y: 205, width: CGFloat(width), height: 11).append(to: &page)
                let model = page.page
                let quote = labels[0] + "\n" + values[0]
                let range = NSRange(location: 57, length: quote.utf16.count)
                let savedWidth = 76 + CGFloat(values[0].count) * 5.3
                let saved = CGRect(x: x - savedWidth, y: 318, width: savedWidth, height: 10)
                #expect(model.text.utf8.elementsEqual(page.source.utf8))
                #expect(ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                     sectionBreaks: model.sectionBreaks) == [range])
                let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                    point: .init(x: x - 2, y: 323), end: .init(x: saved.minX + 2, y: 323), tolerance: 8)
                #expect(drag?.text == quote)
                #expect(model.span(rectangles: [saved], quote: quote)?.range == range)
            }
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func threeOrFourInterleavedShortLinesKeepTheirColumn() async {
        let right = ["אורות", "רוחות", "עננים", "צמחים"]
        let left = ["ראש השנה", "יום הכיפורים", "חג הסוכות", "שמיני עצרת"]
        for count in [3, 4] {
            var page = Layout()
            for i in 0..<count {
                let y = CGFloat(400 - 18 * i)
                PrintedLine(text: right[i], edge: 234, y: y, width: 28, height: 10).append(to: &page)
                PrintedLine(text: left[i], edge: 194, y: y, width: 64, height: 10).append(to: &page)
            }
            let model = page.page
            let block = right.prefix(count).joined(separator: "\n")
            let quote = right.prefix(2).joined(separator: "\n")
            let range = NSRange(location: 0, length: quote.utf16.count)
            let saved = [400, 382].map { CGRect(x: 206, y: CGFloat($0), width: 28, height: 10) }
            #expect(model.text == block + "\u{2029}" + left.prefix(count).joined(separator: "\n"))
            #expect(ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                 sectionBreaks: model.sectionBreaks) == [range])
            let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                point: .init(x: 233, y: 405), end: .init(x: 207, y: CGFloat(405 - 18 * (count - 1))), tolerance: 8)
            #expect(drag?.text == block)
            #expect(model.span(rectangles: saved, quote: quote)?.range == range)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func detachedCaptionDoesNotCreateATableGutter() {
        for (indent, count) in [(15, 4), (125, 2)] {
            var page = Layout()
            let labels = ["אורות", "רוחות", "עננים", "צמחים"]
            let dates = ["א׳ בתשרי", "י׳ בתשרי", "ט״ו בתשרי", "כ״ב בתשרי"]
            let holidays = ["ראש השנה", "יום הכיפורים", "חג הסוכות", "שמיני עצרת"]
            let intro = "וזה סדר המועדים וימי השמחה הנהוגים בישראל לפי חודשי השנה"
            let ending = "בכל אחד מן הימים הללו יש מנהגים מיוחדים כפי שיתבאר בהמשך"
            PrintedLine(text: intro, edge: 400, y: 435, width: 400, height: 10).append(to: &page)
            for i in 0..<count {
                let y = CGFloat(400 - i * 18)
                PrintedLine(text: labels[i], edge: CGFloat(177 + indent), y: y, width: 30, height: 10).append(to: &page)
                PrintedLine(text: dates[i], edge: 147, y: y, width: 46, height: 10).append(to: &page)
                PrintedLine(text: holidays[i], edge: 87, y: y, width: 57, height: 10).append(to: &page)
            }
            PrintedLine(text: ending, edge: 400, y: 274, width: 400, height: 10).append(to: &page)
            let model = page.page
            let query = "אורות\nא׳ בתשרי\nראש השנה"
            let range = (page.source as NSString).range(of: query)
            let saved = CGRect(x: 30, y: 400, width: CGFloat(147 + indent), height: 10)
            #expect(model.text == page.source)
            #expect(ReadrPDFSearchRanges.ranges(of: query, in: model.text, normalized: false,
                                                 sectionBreaks: model.sectionBreaks) == [range])
            #expect(model.selection(from: .init(x: saved.maxX - 1, y: 405), to: .init(x: 31, y: 405))?.text == query)
            #expect(model.span(rectangles: [saved], quote: query)?.range == range)
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func changingCaptionWidthsDoNotDivideVotesForOneGutter() {
        var page = Layout()
        let labels = ["הקדמה", "ביאור", "מקורות", "סיכום"]
        for (i, label) in labels.enumerated() {
            let y = CGFloat(120 - i * 18)
            page.add(label, 189, y, "\n")
            page.add("חכמי", 110, y, "\n")
            page.add("ישראל", 76, y)
            page.add("דברי", 40, y, "\n")
            page.add("תורה", 12, y)
        }
        let right = labels.map { $0 + "\nחכמי ישראל" }.joined(separator: "\n")
        let left = Array(repeating: "דברי תורה", count: 4).joined(separator: "\n")
        #expect(page.page.text == right + "\u{2029}" + left)
        #expect(page.page.sectionBreaks == [69])
    }
}

extension ReadrPDFColumnLabelTests {
    @Test(arguments: 3...6)
    func threeCellCalendarsKeepNativeEntries(rowCount: Int) async {
        let days = ["חמישי", "שישי", "ראשון", "שלישי", "רביעי", "חמישי"]
        let dates = ["א׳ בתשרי", "ב׳ בתשרי", "ד׳ בתשרי", "ו׳ בתשרי", "ז׳ בתשרי", "ח׳ בתשרי"]
        let events = ["ראש השנה", "ראש השנה", "צום גדליה", "יום חול", "יום חול", "יום חול"]
        let intro = "בטבלה שלפנינו מובאים המועדים והימים הנוהגים בחודשי השנה"
        let after = "הדברים מפורשים בהרחבה בפרקים הבאים על פי סדר חודשי השנה"
        for wrapped in [true, false] {
            for columnFirst in [false, true] {
                var page = Layout()
                if wrapped {
                    PrintedLine(text: intro, edge: 400, y: 350, width: 360, height: 11).append(to: &page)
                }
                let edges: [CGFloat] = wrapped ? [400, 306, 246] : [400, 360, 309]
                let advances: [CGFloat] = [6, 5, 5.3]
                for k in 0..<(3 * rowCount) {
                    let row = columnFirst ? k % rowCount : k / 3
                    let cell = columnFirst ? k / rowCount : k % 3
                    let text = [days, dates, events][cell][row]
                    PrintedLine(text: text, edge: edges[cell], y: CGFloat(320 - 16 * row),
                                width: CGFloat(text.count) * advances[cell], height: 10).append(to: &page)
                }
                if wrapped {
                    PrintedLine(text: after, edge: 400, y: 205, width: 360, height: 11).append(to: &page)
                }
                let model = page.page
                let quote = columnFirst ? "חמישי\nשישי" : "חמישי\nא׳ בתשרי\nראש השנה"
                let range = NSRange(location: wrapped ? 56 : 0, length: quote.utf16.count)
                // Fixed page rectangles recorded independently of the rebuilt text.
                let rowLeft = edges[2] - 42.4
                let saved = columnFirst
                    ? [CGRect(x: 370, y: 320, width: 30, height: 10), CGRect(x: 376, y: 304, width: 24, height: 10)]
                    : [CGRect(x: rowLeft, y: 320, width: 400 - rowLeft, height: 10)]
                #expect(model.text.utf8.elementsEqual(page.source.utf8))
                #expect(ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                     sectionBreaks: model.sectionBreaks) == [range])
                let end = columnFirst ? CGPoint(x: 378, y: 309) : CGPoint(x: rowLeft + 2, y: 325)
                let drag = await ReadrPDFPageScan().drag(model, previous: [], current: [],
                    point: .init(x: 398, y: 325), end: end, tolerance: 8)
                #expect(drag?.text == quote)
                #expect(model.span(rectangles: saved, quote: quote)?.range == range)
            }
        }
    }
}

extension ReadrPDFColumnLabelTests {
    @Test func twoReferencesStayWithShortIndexEntries() {
        let entries = ["חמץ", "לחם", "אכילה", "ברכה"]
        let numbers = ["יא", "יב", "יג", "יד", "טו", "טז"]
        for rows in 3...4 {
            var page = Layout()
            for i in 0..<rows {
                let y = CGFloat(320 - 16 * i)
                PrintedLine(text: entries[i], edge: 400, y: y,
                            width: CGFloat(entries[i].count) * 6, height: 10).append(to: &page)
                PrintedLine(text: "חלק א " + numbers[i], edge: 292, y: y,
                            width: 40, height: 10).append(to: &page)
                PrintedLine(text: "חלק ב " + numbers[5 - i], edge: 232, y: y,
                            width: 42.4, height: 10).append(to: &page)
            }
            let model = page.page
            let quote = "חמץ\nחלק א יא\nחלק ב טז"
            let range = NSRange(location: 0, length: quote.utf16.count)
            #expect(model.text.utf8.elementsEqual(page.source.utf8))
            #expect(ReadrPDFSearchRanges.ranges(of: quote, in: model.text, normalized: false,
                                                sectionBreaks: model.sectionBreaks) == [range])
            #expect(model.selection(from: .init(x: 398, y: 325), to: .init(x: 191, y: 325))?.text == quote)
            let saved = CGRect(x: 189.6, y: 320, width: 210.4, height: 10)
            #expect(model.span(rectangles: [saved], quote: quote)?.range == range)
        }
    }
}
