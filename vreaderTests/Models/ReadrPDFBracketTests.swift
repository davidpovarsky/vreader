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
                #expect(model.correctedText(forNative: [full]) == logical)
                #expect(model.correctedText(forNative: [range]) == query)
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
        let words = ["דף", "שָׁם", "ג׳:", "f(x)", "New York", "1990", "פרק 3", "עמ' 12", "תשפ״ד 2024", "א2", "😀", "e\u{301}"]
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

extension ReadrPDFBracketTests {
    @Test func aReorderedRowDoesNotSplitOtherRowsQuotes() {
        for space in [" ", "  ", "\t", "\u{a0}"] {
            let words = "פרק" + space + "מו"
            let printed = ")" + words + "("
            let logical = "(" + words + ")"
            var layout = Layout()
            layout.add("ראה " + printed + " כאן", 10, 80)
            layout.add("אב", 20, 60, "\n")
            layout.add("גד", 50, 60)
            let model = layout.page
            #expect(model.text == "ראה " + logical + " כאן\nגד אב")
            #expect(model.needsRangeMapping)
            let hit = NSRange(location: 4, length: printed.utf16.count)
            #expect(model.ranges(forNative: hit) == [hit])
            for saved in [printed, logical] {
                #expect(model.legacyRanges(of: saved) == [hit])
            }
            #expect(model.legacyRanges(of: words) == [NSRange(location: 5, length: words.utf16.count)])
            let last = (model.source as NSString).range(of: "אב גד")
            #expect(model.savedRanges(forNative: last) == [
                NSRange(location: last.location + 3, length: 2), NSRange(location: last.location, length: 2)
            ])
            let throughFirstWord = NSRange(location: 0, length: last.location + 2)
            #expect(model.ranges(forNative: throughFirstWord) == [
                NSRange(location: 0, length: last.location - 1), NSRange(location: last.location + 3, length: 2)
            ])
        }
    }

    @Test func mappedWhitespaceNeverEnclosesUnselectedGlyphs() {
        var layout = Layout()
        layout.add("ראה )פרק מו( כאן", 10, 80)
        layout.add("אב", 20, 60, "\n")
        layout.add("גד", 50, 60)
        layout.add("הו זח", 10, 40, "\n")
        let model = layout.page
        #expect(model.needsRangeMapping)
        for start in 0..<model.source.utf16.count {
            for end in (start + 1)...model.source.utf16.count {
                let range = NSRange(location: start, length: end - start)
                let mapped = model.ranges(forNative: range)
                let nativeGlyphs = model.entries.filter { NSLocationInRange($0.glyph.range.location, range) }
                let selected = model.entries.filter { entry in
                    mapped.contains { NSLocationInRange(entry.logical.location, $0) }
                }
                #expect(selected.map(\.logical) == nativeGlyphs.map(\.logical))
            }
        }
    }

    @Test func openIntervalsKeepBothEndpointsInCopy() {
        for source in ["הקטע הפתוח ]א, ב[", "הקטע הפתוח ]א,ב[ וגם ]ג,ד[", "ראה ]עמ' 12["] {
            let model = page(source)
            #expect(model.text.utf8.elementsEqual(source.utf8))
            let full = NSRange(location: 0, length: source.utf16.count)
            #expect(model.selectionSpan(for: full)?.text == source)
        }
    }

    @Test(arguments: ["עמ' 12", "דף יב ע״א, 3", "תשפ״ד 2024", "פרק 3", "פרק 3, סעיף ב"])
    func numberedCitations(_ content: String) {
        let printed = ")" + content + "("
        let logical = "(" + content + ")"
        let model = page(printed)
        let full = NSRange(location: 0, length: printed.utf16.count)
        #expect(model.text == logical)
        #expect(model.selectionSpan(for: full)?.text == logical)
        #expect(model.legacyRanges(of: printed) == [full])
        #expect(model.legacyRanges(of: logical) == [full])
        #expect(ReadrPDFSearchRanges.ranges(of: logical, in: model.text, normalized: true) == [full])
    }

    @Test func uncertainPairsAreLocalButBrokenGroupsVetoTheLine() {
        for uncertain in [")abc(", ")א 2(", "]א, ב[", ")123(", ")טלפון 050 1234567("] {
            let source = ")דף( וגם " + uncertain + " ואז )שם("
            #expect(ReadrPDFBrackets.restored(in: source) == "(דף) וגם " + uncertain + " ואז (שם)")
        }
        for group in [")ספר (פרק) שם(", ")פרק ]א[ שם(", "((פרק))", "ראה )ספר", ")דף f(x) כאן("] {
            let source = ")דף( וגם " + group + " ואז )שם("
            #expect(ReadrPDFBrackets.restored(in: source) == source)
        }
    }

    @Test func wrappedPrintedCitationDoesNotSuppressTheNextLine() {
        for gap in ["\n", "\r\n", "\u{2028}"] {
            let prefix = ")פרק" + gap + "מו(" + gap
            let source = prefix + ")דף(" + gap + "]שם["
            #expect(ReadrPDFBrackets.restored(in: source) == prefix + "(דף)" + gap + "[שם]")
            let prose = "ראה )פרק" + gap + "מו( כאן" + gap
            #expect(ReadrPDFBrackets.restored(in: prose + ")דף(") == prose + "(דף)")
            let balanced = "(ראשון" + gap + ")פרק" + gap + "מו(" + gap + ")דף(" + gap + "סוף)"
            #expect(ReadrPDFBrackets.restored(in: balanced) == balanced)
        }
        let nested = "א( ב( )דף(\nעוד))"
        #expect(ReadrPDFBrackets.restored(in: nested) == nested)
        #expect(ReadrPDFBrackets.restored(in: "א( ב( ]שם[.\n)דף(") == "א) ב) [שם].\n(דף)")
        #expect(ReadrPDFBrackets.restored(in: ")abc(\n)דף(") == ")abc(\n(דף)")
    }

    @Test func generatedNumbersAndExpressionsKeepTheirBytes() {
        for n in ["1", "12", "2024", "0512345678", "٣"] {
            for source in [
                "אם 3 >" + n + " וגם 1< 4", "א) " + n, "(א " + n, n + ") דבר",
                "ראה )א " + n + "(", "פונקציה f(" + n + ")", "שם(" + n + ")",
                "טלפון (02) 555-" + n, "טלפון )02( 555-" + n, ")טלפון 050 " + n + "(",
                ")עמ' " + n + "+1(", ")פרק " + n + "=3(", "ראה ]א, " + n + "[",
                "ראה (פרק " + n + ")", "ראה (עמ' " + n + ") וגם [דף " + n + "]"
            ] {
                for prefix in ["", "שלום ", "(פרק 3) ", "א)\n", "f(x) — "] {
                    let text = prefix + source
                    #expect(ReadrPDFBrackets.restored(in: text).utf8.elementsEqual(text.utf8), "\(text)")
                }
            }
        }
    }
}

extension ReadrPDFBracketTests {
    @Test func nativeCopyUsesPageShapesEvenForOneEndpoint() {
        let model = page("ראה )פרק מו( כאן")
        let start = NSRange(location: 4, length: 4)
        let end = NSRange(location: 8, length: 4)
        let empty = NSRange(location: 8, length: 0)
        #expect(model.correctedText(forNative: [start]) == "(פרק")
        #expect(model.correctedText(forNative: [end]) == " מו)")
        #expect(model.correctedText(forNative: [start, empty, end]) == "(פרק מו)")
        #expect(model.correctedText(forNative: [start, end]) == "(פרק מו)")
        for parts in [[], [empty], [end, start], [start, start], [start, NSRange(location: 9, length: 3)],
                      [NSRange(location: -1, length: 1)], [NSRange(location: 1, length: Int.max)],
                      [NSRange(location: NSNotFound, length: 1)], [start, NSRange(location: 8, length: -1)]] {
            #expect(model.correctedText(forNative: parts) == nil)
        }
        #expect(page("😀 אב").correctedText(forNative: [NSRange(location: 0, length: 1)]) == nil)
    }

    @Test func nativeCopyRequiresCompleteLocalMapping() {
        var layout = Layout()
        layout.add("אב", 20, 80)
        layout.add("גד", 50, 80)
        layout.add("ראה )פרק מו( כאן", 10, 60, "\n")
        let model = layout.page
        #expect(model.text == "גד אב\nראה (פרק מו) כאן")
        let hit = (layout.source as NSString).range(of: ")פרק מו(")
        #expect(model.correctedText(forNative: [hit]) == "(פרק מו)")
        #expect(model.correctedText(forNative: [NSRange(location: 0, length: 5)]) == nil)
        layout.glyphs.removeAll { $0.range.location == hit.location + 1 }
        #expect(layout.page.correctedText(forNative: [hit]) == nil)

        let two = columns(")פרק מו(", ")שם(", separator: "\n", stride: 270)
        let split = two.page
        #expect(split.sectionBreaks.count == 1)
        let right = (two.source as NSString).range(of: ")פרק מו(")
        let left = (two.source as NSString).range(of: ")שם(")
        #expect(split.correctedText(forNative: [right]) == "(פרק מו)")
        #expect(split.correctedText(forNative: [left]) == "(שם)")
        #expect(split.correctedText(forNative: [right, left]) == nil)
        #expect(split.correctedText(forNative: [NSUnionRange(right, left)]) == nil)
    }
}

extension ReadrPDFBracketTests {
    @Test func listClosersCannotCancelLaterOpenings() {
        for prefix in ["א) השוו ", "א) ב) השוו ", "א] השוו "] {
            for gap in ["\n", "\r\n", "\u{2028}"] {
                let source = prefix + "(ברכות" + gap + ")וכן(שבת" + gap + "פרק א)"
                #expect(ReadrPDFBrackets.restored(in: source).utf8.elementsEqual(source.utf8))
            }
        }
    }

    @Test func semicolonIntervalsStayOpenBesideCitations() {
        for interval in ["]א; ב[", "]א;ב[", "]א, ב["] {
            let source = "הקטע הפתוח " + interval
            #expect(page(source).text == source)
            #expect(page("ראה )דף( וכן " + interval).text == "ראה (דף) וכן " + interval)
        }
    }

    private final class CaptureBundle {}

    @Test func visualCaptureKeepsSelectedSpacesAroundTheCitation() throws {
        let url = Bundle(for: CaptureBundle.self).url(forResource: "visual-glyphs", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Fixtures/PDF/visual-glyphs.json")
        let dump = try JSONDecoder().decode(ReadrPDFGlyphDump.self, from: Data(contentsOf: url))
        let source = try #require(dump.string) as NSString
        let model = dump.replay(restoring: source.replacingCharacters(in: NSRange(location: 57, length: 8),
                                                                    with: ")פרק מו("))
        for (left, right) in [("", " "), (" ", ""), (" ", " ")] {
            let native = NSRange(location: 57 - left.count, length: 8 + left.count + right.count)
            let logical = NSRange(location: 359 - left.count, length: native.length)
            let quote = left + "(פרק מו)" + right
            #expect(model.savedRanges(forNative: native) == [logical])
            #expect(model.legacyRanges(of: quote) == [logical])
            #expect(model.legacyRanges(of: left + ")פרק מו(" + right) == [logical])
            #expect(model.correctedText(forNative: [native]) == quote)
        }
    }

    @Test func edgeBreaksRequireUnchangedNeighboursOnOneRow() {
        for gap in [" ", "\n", "\r\n", "\t"] {
            for sameRow in [true, false] {
                var layout = Layout()
                layout.add("אב", 20, 100)
                layout.add("גד", 50, 100)
                layout.add("ראה", 130, 80, "\n")
                layout.add(")פרק מו(", 60, sameRow ? 80 : 60, gap)
                layout.add("כאן", 12, sameRow ? 80 : 40, gap)
                let model = layout.page
                let selected = gap + ")פרק מו(" + gap
                let native = (layout.source as NSString).range(of: selected)
                let expected = gap + "(פרק מו)" + gap
                #expect(model.needsRangeMapping)
                #expect(model.correctedText(forNative: [native]) == (sameRow ? expected : nil))
                #expect(model.legacyRanges(of: selected) == (sameRow ? [native] : []))
            }
        }
    }
}
