import Foundation
import Testing
@testable import vreader

@Suite("Hebrew PDF page geometry")
struct ReadrPDFReadingOrderTests {
    // Controlled glyph positions let us reproduce PDFKit's false breaks and
    // missing spaces independently of the installed fonts and platform.
    private struct Page {
        var text = ""
        var glyphs: [ReadrPDFGlyph] = []

        mutating func add(_ word: String, at x: CGFloat, _ y: CGFloat,
                          gap: String = "\n", rtl: Bool = true, height: CGFloat = 12) {
            if !text.isEmpty { text += gap }
            for (index, letter) in word.enumerated() {
                let position = rtl ? word.count - index - 1 : index
                let box = CGRect(x: x + 6 * CGFloat(position), y: y, width: 6, height: height)
                let range = NSRange(location: text.utf16.count, length: String(letter).utf16.count)
                glyphs.append(ReadrPDFGlyph(text: String(letter), range: range, bounds: box))
                text.append(letter)
            }
        }

        var lines: [ReadrPDFOrderedLine] {
            ReadrPDFReadingOrder.lines(glyphs, source: text)
        }

        var rows: [String] {
            lines.map { $0.words.map { $0.map(\.text).joined() }.joined(separator: " ") }
        }
    }

    @Test func reversedWordsInterleavedColumnsAndTwoIdenticalMatches() {
        var page = Page()
        page.add("רבינו", at: 20, 110)
        page.add("דברי", at: 53, 110, gap: "")
        page.add("ימים", at: 110, 110)
        page.add("כמה", at: 137, 110)
        page.add("מעט,", at: 23, 94)
        page.add("מעט", at: 50, 94)
        page.add("דברי", at: 114, 94)
        page.add("ואין", at: 141, 94)
        #expect(page.rows == ["כמה ימים", "ואין דברי", "דברי רבינו", "מעט מעט,"])
        let lines = page.lines
        #expect(lines.map(\.column) == [0, 0, 1, 1])
        let matches = lines.flatMap(\.words).filter { $0.map(\.text).joined() == "דברי" }
        #expect(matches.compactMap { $0.first?.bounds.midX } == [135, 74])
        let offsets = lines.flatMap(\.words).flatMap { $0 }.map(\.range)
        #expect(Set(offsets) == Set(page.glyphs.map(\.range)))
        #expect(offsets.count == page.glyphs.count)
    }

    @Test func smallerParentheticalTextUsesOneBaselineAndRetainsNiqqud() {
        var page = Page()
        page.add("גואל", at: 98, 200)
        page.add("(זוה״ק", at: 59, 200, height: 9)
        page.add("ח״ב)", at: 32, 200, height: 9)
        page.add("שָׁלוֹם", at: 5, 200)
        #expect(page.rows == ["גואל (זוה״ק ח״ב) שָׁלוֹם"])
        #expect(page.lines.first?.words.last?.first?.range.length == 3)
    }

    @Test func visualGapsSplitGluedWordsAndTouchingFragmentsStayTogether() {
        var page = Page()
        page.add("ימים", at: 5, 80)
        page.add("כמה", at: 31, 80, gap: "")
        page.add("ול", at: 76, 80)
        page.add("עמול", at: 52, 80, gap: " ")
        #expect(page.rows == ["ולעמול כמה ימים"])
    }

    @Test func tightlyJustifiedLinesCanHaveTinyOrNegativeWordSpacing() {
        // The fixture subtracts all advances from the available width.
        // When the result is negative, adjacent words overlap slightly.
        for spacing: CGFloat in [-2.8, -0.45, 0.19, 0.9] {
            var page = Page()
            page.add("הוא", at: 78 + 2 * spacing, 90)
            page.add("דבר", at: 60 + spacing, 90, gap: "")
            page.add("חדש", at: 42, 90, gap: "")
            #expect(page.rows == ["הוא דבר חדש"])
        }
    }

    @Test func touchingReversedNativeWordsStillHaveDifferentRuns() {
        var page = Page()
        page.add("ימים", at: 10, 40)
        page.add("כמה", at: 34, 40)
        #expect(page.rows == ["כמה ימים"])
    }

    @Test func consecutiveIndicesDoNotSplitAnIntactHebrewRun() {
        var page = Page()
        page.add("שלום", at: 20, 40, rtl: false)
        #expect(page.rows == ["שלום"])
    }

    @Test func isolatedKerningDoesNotSplitAWord() {
        var page = Page()
        page.add("הי", at: 35, 40)
        page.add("ום", at: 23.25, 40, gap: "")
        #expect(page.rows == ["היום"])
    }

    @Test func fullWidthNotesFollowBothColumnsAndShareASection() {
        var page = Page()
        for y in [100, 84] as [CGFloat] {
            page.add("ימין", at: 70, y)
            page.add("שמאל", at: 10, y)
        }
        for y in [62, 48] as [CGFloat] {
            page.add("שורה", at: 70, y, height: 9)
            page.add("רחבה", at: 40, y, height: 9)
            page.add("מאוד", at: 10, y, height: 9)
        }
        #expect(page.rows == ["ימין", "ימין", "שמאל", "שמאל", "שורה רחבה מאוד", "שורה רחבה מאוד"])
        #expect(page.lines.map(\.column) == [0, 0, 1, 1, 2, 2])
    }

    @Test func staggeredRowsStillBelongToSeparateColumns() {
        var page = Page()
        page.add("ימין", at: 70, 100)
        page.add("שמאל", at: 10, 92)
        page.add("ימין", at: 70, 84)
        page.add("שמאל", at: 10, 76)
        #expect(page.rows == ["ימין", "ימין", "שמאל", "שמאל"])
        #expect(page.lines.map(\.column) == [0, 0, 1, 1])
    }

    @Test func isolatedWideWordSpaceDoesNotCreateColumns() {
        var page = Page()
        page.add("פרק", at: 100, 90)
        page.add("א", at: 10, 90, gap: "  ")
        page.add("המשך", at: 70, 75)
        page.add("הפרק", at: 42, 75, gap: " ")
        #expect(page.rows == ["פרק א", "המשך הפרק"])
        #expect(page.lines.map(\.column) == [0, 0])
    }

    @Test func leftToRightRunsRetainWordAndNumberOrder() {
        var page = Page()
        page.add("סוף", at: 10, 90)
        page.add("New", at: 31, 90, rtl: false)
        page.add("York", at: 52, 90, rtl: false)
        page.add("2026", at: 79, 90, rtl: false)
        page.add("תחילה", at: 106, 90)
        page.add("Page", at: 10, 74, rtl: false)
        page.add("22", at: 37, 74, rtl: false)
        #expect(page.rows == ["תחילה New York 2026 סוף", "Page 22"])
    }

    @Test func noGeometryYieldsNoLines() {
        #expect(Page().lines.isEmpty)
    }

    @Test func touchingBoxesDoNotDisproveASpace() {
        var page = Page()
        page.add("שלום", at: 34, 40)
        page.add("עולם", at: 10, 40, gap: " ")
        #expect(page.rows == ["שלום עולם"])
    }

    @Test func repeatedFractionalKerningInsideOneWord() {
        var page = Page()
        page.add("בר", at: 34.6, 40)
        page.add("אש", at: 22.3, 40, gap: "")
        page.add("ית", at: 10, 40, gap: "")
        #expect(page.rows == ["בראשית"])
    }

    @Test func mirroredBracketsBelongToThePhraseAndYearsRetainTheirOrder() {
        var page = Page()
        page.add("תחילה", at: 91, 90)
        page.add("(", at: 82, 90, gap: " ")
        page.add("New", at: 37, 90, gap: "", rtl: false)
        page.add("York", at: 58, 90, gap: " ", rtl: false)
        page.add(")", at: 31, 90, gap: "")
        page.add("סוף", at: 10, 90, gap: " ")
        page.add("בשנים", at: 85, 74)
        page.add("2025", at: 58, 74, gap: " ", rtl: false)
        page.add("2026", at: 31, 74, gap: " ", rtl: false)
        page.add("סוף", at: 10, 74, gap: " ")
        #expect(page.rows == ["תחילה (New York) סוף", "בשנים 2025 2026 סוף"])
    }

    @Test func repeatedWideHeadingSpacesDoNotMakeColumns() {
        var page = Page()
        page.add("פרק", at: 100, 90)
        page.add("א", at: 10, 90, gap: " ")
        page.add("פרק", at: 100, 75)
        page.add("ב", at: 10, 75, gap: " ")
        #expect(page.rows == ["פרק א", "פרק ב"])
        #expect(page.lines.map(\.column) == [0, 0])
    }

    @Test func shortFootnoteContinuationSharesTheFullWidthBlock() {
        var page = Page()
        for y in [100, 84] as [CGFloat] {
            page.add("ימין", at: 70, y)
            page.add("שמאל", at: 10, y)
        }
        page.add("שורה", at: 70, 62, height: 9)
        page.add("רחבה", at: 40, 62, height: 9)
        page.add("מאוד", at: 10, 62, height: 9)
        page.add("סוף", at: 76, 49, height: 9)
        #expect(page.lines.map(\.column) == [0, 0, 1, 1, 2, 2])
        let model = ReadrPDFPageText(source: page.text, glyphs: page.glyphs)
        let span = model.selection(from: CGPoint(x: 93, y: 66), to: CGPoint(x: 77, y: 53))
        #expect(span?.text == "שורה רחבה מאוד\nסוף")
    }

    @Test func variedNativeMixedLinesKeepYearsAndPunctuation() {
        for spacing: CGFloat in [-0.2, 0, 0.3, 2, 5] {
            for (open, close) in [("(", ")"), ("[", "]")] {
                for mirrored in [true, false] {
                    var page = Page()
                    let x = 92 + spacing
                    page.add("שָׁלוֹם", at: x + 54 + 2 * spacing, 90)
                    page.add(open, at: mirrored ? x + 48 + spacing : x, 90, gap: " ")
                    page.add("New", at: x + 6, 90, gap: "", rtl: false)
                    page.add("York", at: x + 24 + spacing, 90, gap: " ", rtl: false)
                    page.add(close, at: mirrored ? x : x + 48 + spacing, 90, gap: "")
                    page.add("2024", at: 62 + spacing, 90, gap: " ", rtl: false)
                    page.add("2026", at: 38, 90, gap: " ", rtl: false)
                    page.add("ע״ש", at: 17, 90, gap: " ")
                    #expect(page.rows == [page.text])
                }
            }
        }
    }

    @Test func variedKerningAndJustifiedSpacesPreserveIntactWords() {
        for gap: CGFloat in [-0.6, -0.3, 0, 0.12, 0.3, 0.62, 0.9] {
            for space: CGFloat in [0, 1.8, 4, 11] {
                var page = Page()
                page.add("שָׁלוֹם", at: 46 + space + 2 * gap, 100)
                page.add("בר", at: 34 + 2 * gap, 100, gap: " ")
                page.add("אש", at: 22 + gap, 100, gap: "")
                page.add("ית", at: 10, 100, gap: "")
                #expect(page.rows == [page.text])
            }
        }
    }

    @Test func variedColumnLengthsWithNotesAndPageNumbers() {
        for short in 1...4 {
            for leftShort in [true, false] {
                for side: CGFloat in [10, 45, 76] {
                    var page = Page()
                    let left = leftShort ? short : 5
                    let right = leftShort ? 5 : short
                    for row in 0..<5 {
                        let y: CGFloat = 175 - CGFloat(row) * 16
                        if row < left { page.add("שמאל", at: 10, y) }
                        if row < right { page.add("ימין", at: 70, y) }
                    }
                    page.add("שורה", at: 70, 88, height: 9)
                    page.add("רחבה", at: 40, 88, height: 9)
                    page.add("מאוד", at: 10, 88, height: 9)
                    page.add("ע״ש", at: 76, 74, height: 9)
                    page.add("122", at: side, 32, rtl: false, height: 9)
                    let columns = Array(repeating: 0, count: right) + Array(repeating: 1, count: left)
                    #expect(page.lines.map(\.column) == columns + [2, 2, 3])
                    #expect(page.rows.last == "122")
                }
            }
        }
    }
}
