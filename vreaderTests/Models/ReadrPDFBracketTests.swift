import Foundation
import Testing
@testable import vreader

/// Controlled native offsets and baselines reproduce iOS bracket shapes in Linux CI.
@Suite("Hebrew PDF bracket preservation")
struct ReadrPDFBracketTests {
    private typealias Layout = ReadrPDFLayoutReviewTests.Layout

    private func page(_ text: String) -> ReadrPDFPageText {
        var layout = Layout()
        layout.add(text, 10, 80)
        return layout.page
    }

    @Test func printedCitationsReadCopyAndSearchAtTheirNativeOffsets() throws {
        for (printed, logical, query) in [
            ("גואל )זוה״ק ח״ב קטו:( והיות", "גואל (זוה״ק ח״ב קטו:) והיות", "(זוה״ק ח״ב קטו:)"),
            (")פרק מו(", "(פרק מו)", "(פרק מו)")
        ] {
            for source in [printed, logical] {
                let model = page(source)
                #expect(model.text.utf8.elementsEqual(logical.utf8))
                #expect(model.text.utf16.count == source.utf16.count)
                let full = NSRange(location: 0, length: source.utf16.count)
                let range = (logical as NSString).range(of: query)
                #expect(model.ranges(forNative: full) == [full])
                #expect(model.savedRanges(forNative: range) == [range])
                let copy = try #require(model.selectionSpan(for: range))
                #expect(copy.text == query)
                #expect(model.canVerifyDrag(copy))
                #expect(model.selectionSpan(for: full)?.text == logical)
                for normalized in [true, false] {
                    #expect(ReadrPDFSearchRanges.ranges(of: query, in: model.text, normalized: normalized) == [range])
                    #expect(ReadrPDFSearchRanges.ranges(of: logical, in: model.text, normalized: normalized) == [full])
                }
            }
        }
    }

    @Test func oldQuoteCannotMoveToTheOnlyRemainingExactSpelling() {
        let model = page("א( א)ב (ג) )ד(")
        let old = "א) א(ב (ג) (ד)"
        let original = NSRange(location: 0, length: 2)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "א)", in: old) == original)
        #expect(model.legacyRanges(of: "א)").isEmpty)
        #expect(model.legacyRanges(of: "א)", after: " א") == [original])
    }

    @Test func reorderedBracketQuoteMustNotTradeRows() {
        var layout = Layout()
        layout.add("אב", 20, 80)
        layout.add("(גד)", 48, 80)
        layout.add("(גד)", 20, 60, "\n")
        layout.add("אב", 58, 60)
        let model = layout.page
        #expect(model.source == "אב (גד)\n(גד) אב")
        #expect(model.text == "(גד) אב\nאב (גד)")
        // The old logical match is on the lower row, the native one on the upper row.
        #expect(model.legacyRanges(of: "אב (גד)").isEmpty)
    }

    @Test func aWrapBetweenCorrectPairsDoesNotCreateAnOutwardPair() {
        for gap in ["\n", "\r\n", "\u{2028}", "\u{2029}"] {
            for (open, close) in [("(", ")"), ("[", "]"), ("{", "}")] {
                let source = open + "ראשון" + gap + close + "דף" + open + gap + "שני" + close
                #expect(ReadrPDFBrackets.restored(in: source).utf8.elementsEqual(source.utf8))
            }
        }
    }

    @Test func bracketContextWorksEvenWhenTheQuoteHasNoBrackets() {
        let single = page("אב )דף( הו")
        let hit = NSRange(location: 4, length: 2)
        #expect(single.legacyRanges(of: "דף", before: "(") == [hit])
        #expect(single.legacyRanges(of: "דף", after: ")") == [hit])
        #expect(single.legacyRanges(of: "דף", before: ")", after: "(") == [hit])
        let repeated = page("אב )דף( הו (דף)")
        #expect(repeated.legacyRanges(of: "דף", before: "(").isEmpty)
        #expect(repeated.legacyRanges(of: "דף", before: "אב (", after: ")") == [hit])
    }

    @Test(arguments: [
        "ראה )דף f(x) כאן(", "ראה )f(x) דף(", "ראה )דף x( כאן", "ראה )x דף( כאן",
        "ראה )דף(x כאן", "ראה x)דף( כאן", "ראה )abc( כאן", "ראה )א 2( כאן",
        "אם 3 >2 וגם 1< 4 (דף)", "אם 3 >2 וגם 1< 4", "ראה >דף< כאן",
        "ראה ))דף(( כאן", "ראה )פרק ]א[ שם(", "ראה )ספר (פרק) שם(", "ראה ))דף( כאן(",
        "ראה )ספר ]דף( כאן", "ראה )דף( כאן(", "ראה (א )דף( ב) כאן",
        "א)ראשון\nב( שני", "אב )דף\nב( שני (שם)", "אב )דף\u{2029}ב( שני (שם)",
        "א) ראשון\nב) שני", "(א ראשון (ב שני", "א) (א", "א( אחד ב( שני"
    ])
    func uncertainBracketsStayLiteral(_ source: String) {
        #expect(ReadrPDFBrackets.restored(in: source).utf8.elementsEqual(source.utf8))
    }

    @Test func aPairDoesNotTurnListMarkersOnAnotherLine() {
        for marker in ["א)", "(א", "א(", ")א"] {
            let source = "אב )דף(\n\(marker) ראשון"
            #expect(ReadrPDFBrackets.restored(in: source) == "אב (דף)\n\(marker) ראשון")
        }
    }

    @Test func physicalLinesWithoutASeparatorCannotFormAPair() {
        var layout = Layout()
        layout.add("ראה )פרק", 80, 80)
        layout.add("מו( כאן", 80, 60)
        let model = layout.page
        #expect(Set(model.entries.map(\.line)).count == 2)
        #expect(model.text.utf8.elementsEqual(layout.source.utf8))
    }

    private func columns(_ right: String, _ left: String, separator: String, stride: Int = 190) -> Layout {
        var layout = Layout()
        for column in 0..<2 {
            for row in 0..<5 {
                let x = CGFloat(10 + (1 - column) * stride)
                let y = CGFloat(180 - 18 * row)
                let first = column == 0 ? (row == 4 ? right : "ימין") : (row == 0 ? left : "שמאל")
                layout.add(first, x + 126, y, row == 0 ? separator : "\n")
                layout.add("שורה", x + 34, y)
                layout.add(row == 0 ? "(ספר)" : "טקסט", x, y)
            }
        }
        return layout
    }

    @Test func verifiedColumnsCannotSupplyEachOthersBracket() {
        let layout = columns("א)ראשון", "ב(", separator: "\n")
        let model = layout.page
        #expect(model.sectionBreaks == [79])
        #expect(model.text.utf8.elementsEqual(layout.source.utf8))
    }

    @Test func generatedCorrectBracketsKeepTheirBytes() {
        let words = ["דף", "שָׁם", "ג׳:", "f(x)", "New York", "1990", "א2", "😀", "e\u{301}"]
        let pairs = [("(", ")"), ("[", "]"), ("{", "}"), ("<", ">")]
        for (a, b) in pairs {
            for (c, d) in pairs {
                for word in words {
                    let nested = a + c + word + d + b
                    for gap in ["", " ", ", ", "–", "\t", "\n", "\r\n", "\u{2028}", "\u{2029}"] {
                        for prefix in ["א) ", "(א ", "ראה ", "3 >2 וגם 1< 4 "] {
                            let source = prefix + nested + gap + a + word + b + "."
                            let result = ReadrPDFBrackets.restored(in: source)
                            #expect(result.utf8.elementsEqual(source.utf8), "\(source.debugDescription)")
                        }
                    }
                    for gap in [" ", "\n"] {
                        let layout = columns(nested, a + word + b, separator: gap, stride: 270)
                        let model = layout.page
                        #expect(model.sectionBreaks.count == 1)
                        #expect(model.text.utf8.elementsEqual(layout.source.utf8))
                    }
                }
            }
        }
    }
}
