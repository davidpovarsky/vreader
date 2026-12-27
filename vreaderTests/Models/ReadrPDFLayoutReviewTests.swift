import Foundation
import Testing
@testable import vreader

/// Physical runs in native stream order. Nil expectations require the exact
/// original UTF-8, including the whitespace chosen by the producer.
@Suite("PDF review layouts")
struct ReadrPDFLayoutReviewTests {
    struct Layout {
        var source = ""
        var glyphs: [ReadrPDFGlyph] = []

        mutating func add(_ word: String, _ x: CGFloat, _ y: CGFloat, _ gap: String = " ",
                          step: CGFloat = 6, latin: Bool = false, height: CGFloat = 10) {
            if !source.isEmpty { source += gap }
            for (index, ch) in word.enumerated() {
                let dx = CGFloat(latin ? index : word.count - index - 1) * step
                glyphs.append(.init(text: String(ch), range: NSRange(location: source.utf16.count,
                    length: ch.utf16.count), bounds: CGRect(x: x + dx, y: y, width: 6, height: height)))
                source.append(ch)
            }
        }

        var page: ReadrPDFPageText { .init(source: source, glyphs: glyphs) }
    }

    enum Case: CaseIterable {
        case identical, middle, partialAnchor, aligned, heading, columns, footer, touching, kerning
        case mirrored, years, chapters, footnote, synthetic, contextual, handles, visual, mixedDamage

        case numbered, lettered, leaders, verseNumbers, wrappedList, standalone, comma, abbreviation
        case trackedWord, savedDrag, unlocatedRow, initialMissing, numberedColumns

        func build(_ p: inout Layout) -> String? {
            switch self {
            case .numbered, .lettered, .leaders, .verseNumbers, .wrappedList:
                for i in 0..<4 {
                    let y = CGFloat(160 - i * 32)
                    if self == .leaders {
                        p.add("כותרת", 116, y, "\r\n")
                        p.add("........", 65, y)
                        p.add(String(121 + i), 8, y, "\n", latin: true)
                    } else {
                        let label = self == .lettered ? ["א.", "ב.", "ג.", "ד."][i]
                            : self == .verseNumbers ? String(i + 12) : "\(i + 1)."
                        p.add(label, 139, y, "\r\n", latin: self != .lettered)
                        p.add("תיאור", 42, y, "\n")
                        if self == .wrappedList { p.add("המשך", 48, y - 14, "\n") }
                    }
                }
            case .numberedColumns:
                for y: CGFloat in [90, 70, 50] {
                    p.add("ימין", 132, y, "\n")
                    p.add("12", 118, y, " ", latin: true)
                    p.add("שמאל", 34, y, "\n")
                    p.add("34", 20, y, " ", latin: true)
                }
                return "ימין 12\nימין 12\nימין 12\u{2029}שמאל 34\nשמאל 34\nשמאל 34"
            case .initialMissing, .unlocatedRow:
                for y: CGFloat in [90, 70, 50] {
                    if y == 70 && self == .initialMissing { p.source += "\nא " }
                    p.add("ימין", 108, y, y == 70 && self == .initialMissing ? "" : "\n")
                    if y == 70 && self == .unlocatedRow { p.source += "\nא" }
                    p.add("שמאל", 10, y, "\n")
                }
                if self == .initialMissing { return "ימין\nא ימין\nימין\u{2029}שמאל\nשמאל\nשמאל" }
            case .standalone:
                for y: CGFloat in [90, 70, 50] {
                    p.add("ימין", 108, y, "\n")
                    if y == 70 { p.source += " א" }
                    p.add("שמאל", 10, y, "\n")
                }
                return "ימין\nימין א\nימין\u{2029}שמאל\nשמאל\nשמאל"
            case .comma:
                p.add("כי", 10, 80)
                p.add("בו,", 22, 80, "")
                return "בו, כי"
            case .abbreviation:
                p.add("ואין", 10, 80)
                p.add("ע״ש.", 34, 80, "")
                return "ע״ש. ואין"
            case .trackedWord:
                for y: CGFloat in [110, 80, 50] {
                    p.add("ברא", 50, y, "\n")
                    p.add("שית", 30, y, "")
                    p.add("יכם", 10, y, "")
                }
            case .identical:
                p.add("דברי", 10, 80)
                p.add("דברי", 40, 80)
            case .middle, .partialAnchor, .savedDrag:
                p.add("אב", 40, 80)
                p.add("גד", 20, 80)
                p.add("הו", 40, 60, "\n")
                p.add("זח", 20, 60)
                p.add("טי", 40, 40, "\n")
                p.add("כל", 20, 40)
                p.glyphs.remove(at: 5)
            case .aligned:
                for i in 0..<4 {
                    let y = CGFloat(80 - i * 16)
                    p.add("אב", 124, y, "\n")
                    p.add("גד", 108, y)
                    p.add("הו", 30, y)
                    p.add("זח", 14, y)
                }
            case .heading: p.add("שיר", 10, 80, step: 10)
            case .columns, .footnote:
                for x: CGFloat in [90, 10] {
                    for y: CGFloat in [100, 84, 68] { p.add(x > 50 ? "ימין" : "שמאל", x, y, "\n") }
                }
                if self == .footnote {
                    for (i, word) in ["שורה", "רחבה", "מאוד", "כאן"].enumerated() {
                        p.add(word, CGFloat(90 - 26 * i), 46, i == 0 ? "\n" : " ", height: 9)
                    }
                    p.add("סוף", 94, 32, "\n", height: 9)
                }
            case .footer, .synthetic, .handles, .mixedDamage:
                p.add("גד", 20, 80)
                p.add("אב", 40, 80, "\n")
                p.add("זח", 20, 60, "\n")
                p.add("הו", 40, 60, "\n")
                if self == .footer {
                    p.add("סוף", 30, 20, "\n")
                    p.glyphs.removeLast()
                    return "אב גד\nהו זח\nסוף"
                }
                if self == .mixedDamage {
                    p.add("שיר", 20, 40, "\r\n  ", step: 10)
                    p.add("טוב", 0, 40, "  ")
                    p.source += "\t"
                    return "אב גד\nהו זח\r\n  שיר  טוב\t"
                }
                return "אב גד\nהו זח"
            case .touching:
                p.add("שלום", 34, 80)
                p.add("עולם", 10, 80)
            case .kerning:
                p.add("בר", 34.6, 80)
                p.add("אש", 22.3, 80, "")
                p.add("ית", 10, 80, "")
            case .mirrored:
                p.add("תחילה", 91, 90)
                p.add("(", 82, 90)
                p.add("New", 37, 90, "", latin: true)
                p.add("York", 58, 90, latin: true)
                p.add(")", 31, 90, "")
                p.add("סוף", 10, 90)
            case .years:
                p.add("בשנים", 85, 74)
                p.add("2025", 58, 74, latin: true)
                p.add("2026", 31, 74, latin: true)
                p.add("סוף", 10, 74)
            case .chapters:
                for (i, letter) in ["א", "ב"].enumerated() {
                    let y = CGFloat(80 - i * 16)
                    p.add("פרק", 110, y, "\n")
                    p.add(letter, 10, y, "  ")
                }
            case .contextual:
                p.add("אב", 20, 80)
                p.add("גד", 40, 80)
                p.add("גד", 20, 60, "\n")
                p.add("אב", 40, 60)
                return "גד אב\nאב גד"
            case .visual:
                for y: CGFloat in [80, 60, 40] {
                    p.add("ימין", 100, y, "\n")
                    p.add("אמצע", 72, y, "")
                    p.add("שמאל", 44, y, "")
                }
                return Array(repeating: "ימין אמצע שמאל", count: 3).joined(separator: "\n")
            }
            return nil
        }
    }

    @Test(arguments: Case.allCases)
    func review(_ layout: Case) throws {
        var p = Layout()
        let repaired = layout.build(&p)
        let model = p.page
        #expect(model.text.utf8.elementsEqual((repaired ?? p.source).utf8))
        switch layout {
        case .identical:
            #expect(model.isRepaired)
            let occurrence = try #require(model.legacyRange(of: "דברי", after: " דברי"))
            #expect(model.span(for: occurrence)?.rectangles.first?.minX == 10)
        case .middle:
            let selection = model.selection(from: .init(x: 49, y: 85), to: .init(x: 23, y: 45))
            #expect(selection?.text == p.source)
            #expect(Set(model.entries.map(\.column)).count == 1)
        case .partialAnchor:
            #expect(model.legacyRanges(of: "הו זח").isEmpty)
        case .savedDrag:
            let drag = try #require(model.selection(from: .init(x: 49, y: 85), to: .init(x: 23, y: 45)))
            #expect(model.span(rectangles: drag.rectangles, quote: drag.text)?.range == drag.range)
            #expect(model.selectionSpan(for: drag.range)?.range == drag.range)
            #expect(model.selectionSpan(for: NSRange(location: 7, length: 4)) == nil)
        case .aligned, .chapters, .numbered, .lettered, .leaders, .verseNumbers, .wrappedList:
            #expect(Set(model.entries.map(\.column)).count == 1)
        case .columns:
            #expect(Set(model.entries.map(\.column)).count == 2)
        case .footnote:
            #expect(model.selection(from: .init(x: 111, y: 50), to: .init(x: 96, y: 36))?.text == "שורה רחבה מאוד כאן\nסוף")
        case .footer, .handles:
            #expect(model.selection(from: .init(x: 49, y: 85), to: .init(x: 23, y: 65))?.text == "אב גד\nהו זח")
        case .synthetic:
            let span = try #require(model.span(for: NSRange(location: 0, length: 3)))
            #expect(model.span(rectangles: span.rectangles, quote: "אב ")?.text == "אב ")
        case .contextual:
            let first = try #require(model.legacyRange(of: "אב גד"))
            #expect(model.bounds(at: first.location)?.minY == 80)
        default: break
        }
    }

    @Test func nativeProseAndTracking() {
        for rows in [1, 4, 8] {
            for step: CGFloat in [5.8, 6, 6.3, 8, 10] {
                for space in [" ", "  ", "\t", "\u{a0}"] {
                    for gutter: CGFloat in [0, 18, 47] {
                        var p = Layout()
                        p.source = "  "
                        for i in 0..<rows {
                            let y = CGFloat(260 - i * 16)
                            p.add("שָׁלוֹם", 146 + gutter, y, "\r\n", step: step)
                            p.add("ע״ש", 120 + gutter, y, space)
                            p.add("שיר", 94, y, space, step: step)
                            p.add("(New", 36, y, space, latin: true)
                            p.add("York)", 62, y, space, latin: true)
                            p.add("2026", 10, y, space, latin: true)
                        }
                        p.source += "  "
                        #expect(p.page.text.utf8.elementsEqual(p.source.utf8))
                    }
                }
            }
        }
    }
}

extension ReadrPDFLayoutReviewTests {
    @Test func nativeBreaksSurviveWithoutChangingTheString() {
        var layout = Layout()
        _ = Case.columns.build(&layout)
        let model = layout.page
        #expect(model.sectionBreaks == [15])
        #expect(!model.isRepaired)
        #expect(!ReadrPDFSearchRanges.isWithinSection(model.text, start: 10, end: 19,
                                                      sectionBreaks: model.sectionBreaks))
        #expect(!ReadrPDFSearchRanges.snippet(in: model.text, range: NSRange(location: 10, length: 4),
                                              sectionBreaks: model.sectionBreaks).contains("שמאל"))
    }

    @Test func freshDragNearOldHandleDoesNotExtendThePreviousSelection() async {
        var layout = Layout()
        _ = Case.handles.build(&layout)
        let worker = ReadrPDFPageScan()
        let original = [NSRange(location: 3, length: 2)]
        let start = CGPoint(x: 41, y: 85), end = CGPoint(x: 23, y: 65)
        let fresh = await worker.drag(layout.page, previous: original, current: [NSRange(location: 6, length: 2)],
                                      point: start, end: end, tolerance: 12)
        #expect(fresh?.text == "ב גד\nהו זח")
        let adjusted = await worker.drag(layout.page, previous: original,
            current: original + [NSRange(location: 6, length: 2)], point: start, end: end, tolerance: 12)
        #expect(adjusted?.text == "אב גד\nהו זח")
    }

    @Test func missingGlyphInOneFragmentRejectsTheEntireSavedAnchor() {
        var layout = Layout()
        _ = Case.partialAnchor.build(&layout)
        let ranges = [NSRange(location: 0, length: 2), NSRange(location: 6, length: 5)]
        #expect(layout.page.savedRanges(forNativeRanges: ranges).isEmpty)
    }
}

extension ReadrPDFLayoutReviewTests {
    @Test func reversalKeepsExplicitWhitespaceAndUnrelatedTracking() {
        for gap in ["  ", "\t", "\u{a0}"] {
            var p = Layout()
            p.add("אחרון", 10, 80)
            p.add("שיר", 60, 80, gap, step: 10)
            p.add("ראשון", 100, 80, gap)
            #expect(p.page.text.utf8.elementsEqual(("ראשון" + gap + "שיר" + gap + "אחרון").utf8))
        }
    }

    @Test func damagedMiddleOfAColumnCannotDetachFromItsNeighbours() throws {
        var p = Layout()
        for y: CGFloat in [100, 84, 68, 52] {
            p.add("הו", 105, y, "\n")
            p.add("זח", 84, y)
            p.add("גד", 12, y, "\n")
            p.add("אב", 32, y, "\n")
        }
        p.glyphs.remove(at: 9)
        let model = p.page
        let drag = try #require(model.selection(from: CGPoint(x: 114, y: 105), to: CGPoint(x: 86, y: 57)))
        #expect(drag.text == Array(repeating: "הו זח", count: 4).joined(separator: "\n"))
        #expect(drag.rectangles.count == 4)
        #expect(drag.fragments.contains { NSLocationInRange(13, $0.range) })
        #expect(model.savedRanges(forNative: NSRange(location: 12, length: 5)).isEmpty)
        #expect(model.span(for: drag.range) == nil)
        #expect(model.canVerifyDrag(drag))
    }

    @Test func repeatedAdvancesInUnalignedHeadingsCannotJustifyEachOther() {
        var p = Layout()
        for y: CGFloat in [110, 80, 50] {
            p.add("ברא", y + 40, y, "\n")
            p.add("שית", y + 20, y, "")
            p.add("יכם", y, y, "")
        }
        #expect(p.page.text.utf8.elementsEqual(p.source.utf8))
    }

    @Test func boundariesOfRepeatedVisualWordsCanUseNativeSpacesAsEvidence() {
        var p = Layout()
        for y: CGFloat in [110, 94, 78, 62] {
            p.add("מילים", 100, y, "\n")
            p.add("ללא", 79, y)
            p.add("רווח", 52, y, "")
            p.add("כאן", 31, y)
        }
        #expect(p.page.text == Array(repeating: "מילים ללא רווח כאן", count: 4).joined(separator: "\n"))
    }
}

extension ReadrPDFLayoutReviewTests {
    @Test func independentlyPlacedRunsWithGluedPairsStillReadDownEachColumn() throws {
        for gap: CGFloat in [-0.4, 0, 0.3, 2.5, 6] {
            var p = Layout()
            for y: CGFloat in [100, 84, 68, 52] {
                for x: CGFloat in [10, 180] {
                    p.add(x > 100 ? "נקרא" : "רבינו", x, y, "\n")
                    p.add(x > 100 ? "הוא" : "דברי", x + (x > 100 ? 24 : 30) + gap, y, "")
                    p.add(x > 100 ? "כי" : "ומקור", x + (x > 100 ? 42 : 54) + 2 * gap, y, "\n")
                }
            }
            let model = p.page
            let words = model.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            #expect(words == (Array(repeating: "כי הוא נקרא", count: 4)
                              + Array(repeating: "ומקור דברי רבינו", count: 4)).joined(separator: " "))
            let match = try #require(model.span(for: (model.text as NSString).range(of: "דברי")))
            #expect(match.rectangles.first?.minX == 40 + gap)
            #expect(model.sectionBreaks.count == 1)
        }
    }
}
