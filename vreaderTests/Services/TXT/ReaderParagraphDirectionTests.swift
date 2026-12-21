// Purpose: Native TXT/Markdown paragraphs take direction and alignment from
// their content, independently of the interface language, without changing the
// text, its offsets or its page boundaries.

#if canImport(UIKit)
import CoreText
import Testing
import UIKit
@testable import vreader

@Suite("ReaderParagraphDirection")
struct ReaderParagraphDirectionTests {

    private let english = "The quick brown fox jumps over the lazy dog again and again until evening comes."
    private let hebrew = "בראשית ברא אלהים את השמים ואת הארץ והארץ היתה תהו ובהו וחשך על פני תהום."

    private func style(_ text: NSAttributedString, at needle: String) throws -> NSParagraphStyle {
        let range = (text.string as NSString).range(of: needle)
        try #require(range.location != NSNotFound)
        return try #require(text.attribute(
            .paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle)
    }

    // MARK: - Detection

    @Test func firstStrongCharacterDecidesWithoutAMajority() {
        #expect(ReaderParagraphDirection.direction(of: "Hello") == .leftToRight)
        #expect(ReaderParagraphDirection.direction(of: "שלום") == .rightToLeft)
        #expect(ReaderParagraphDirection.direction(of: "مرحبا") == .rightToLeft)
        #expect(ReaderParagraphDirection.direction(of: "第一章") == .leftToRight)
        #expect(ReaderParagraphDirection.direction(of: "\u{2022} 12. \u{201C}שלום\u{201D} hello") == .rightToLeft)
        #expect(ReaderParagraphDirection.direction(of: "3) Hello שלום") == .leftToRight)
        #expect(ReaderParagraphDirection.direction(of: "* * * 12 \u{2014} \u{0661}") == nil)
        #expect(ReaderParagraphDirection.direction(of: "") == nil)
    }

    @Test func clearMajorityOutweighsAForeignOpeningWord() {
        #expect(ReaderParagraphDirection.direction(
            of: "PDF הוא פורמט נפוץ מאוד לספרים סרוקים.") == .rightToLeft)
        #expect(ReaderParagraphDirection.direction(
            of: "תורה is the Hebrew word for teaching.") == .leftToRight)
        // Half and half, and anything short of double, keep the first strong character.
        #expect(ReaderParagraphDirection.direction(of: "Hello world שלום עולם") == .leftToRight)
        #expect(ReaderParagraphDirection.direction(of: "שלום עולם Hello world") == .rightToLeft)
        #expect(ReaderParagraphDirection.direction(of: "Hello world שלום לכל העולם") == .leftToRight)
        #expect(ReaderParagraphDirection.direction(of: "PDF קובץ") == .leftToRight)
        // A link is one word, however long.
        #expect(ReaderParagraphDirection.direction(
            of: "ראו https://example.com/a/very/long/path-with-words") == .rightToLeft)
    }

    /// Scrolled, paged and Markdown text must agree on the same paragraph.
    @MainActor
    @Test func everyPathAgreesOnMixedParagraphs() throws {
        for (text, expected) in [
            ("PDF הוא פורמט נפוץ מאוד לספרים סרוקים.", NSWritingDirection.rightToLeft),
            ("תורה is the Hebrew word for teaching.", .leftToRight),
        ] {
            let scrolled = TXTAttributedStringBuilder.build(text: text, config: TXTViewConfig())
            let chapter = TXTAttributedStringBuilder.buildChapterStart(
                text: "\(english)\n\(text)", config: TXTViewConfig(), headingLineLength: 0)
            let range = (chapter.string as NSString).range(of: text)
            let page = NativeTextPagedView.pageSlice(chapter, range: range)
            // The continuation of a paragraph on the next page keeps its side.
            let tail = NativeTextPagedView.pageSlice(
                chapter, range: NSRange(location: range.location + 10, length: range.length - 10))
            let markdown = MDAttributedStringRenderer.render(
                text: "- \(text)", config: .default).renderedAttributedString
            for result in [scrolled, page, tail, markdown] {
                let style = try #require(result.attribute(
                    .paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
                #expect(style.baseWritingDirection == expected)
            }
        }
    }

    @Test func spansCoverTheTextAndNeutralParagraphsFollowTheOneBefore() {
        let text = "* * *\r\nHello\n\n12\nשלום\n***\n😀 World"
        let spans = ReaderParagraphDirection.spans(in: text)
        #expect(spans.map(\.direction) == [.leftToRight, .rightToLeft, .leftToRight])
        var end = 0
        for span in spans {
            #expect(span.range.location == end)
            end = NSMaxRange(span.range)
        }
        #expect(end == (text as NSString).length)
        #expect(spans[1].range.location == (text as NSString).range(of: "שלום").location)
        #expect(spans[2].range.location == (text as NSString).range(of: "😀").location)
        #expect(ReaderParagraphDirection.spans(in: "1\n2\n").isEmpty)
        #expect(ReaderParagraphDirection.spans(in: "").isEmpty)
    }

    // MARK: - TXT

    @Test func txtParagraphsFollowTheirContentAndKeepTheText() throws {
        let text = "\(english)\n\(hebrew)\n\(english)"
        let result = TXTAttributedStringBuilder.build(text: text, config: TXTViewConfig())
        #expect(result.string == text)
        #expect(try style(result, at: "The quick").baseWritingDirection == .leftToRight)
        let rtl = try style(result, at: "בראשית")
        #expect(rtl.baseWritingDirection == .rightToLeft)
        #expect(rtl.alignment == .justified)
    }

    /// The defect on screen: the last line of a justified paragraph hugged the
    /// side of the interface language. Measures the drawn ink: glyph bounding
    /// rects are layout values and need not end at the visible edge of a
    /// right-to-left run.
    @Test func lastJustifiedLineSitsOnTheReadingSide() throws {
        let width: CGFloat = 300
        // A line separator makes the last line short in the same paragraph.
        for (text, isRTL) in [(english + "\u{2028}end", false), (hebrew + "\u{2028}סוף", true)] {
            let justified = TXTAttributedStringBuilder.build(text: text, config: TXTViewConfig())
            let line = try lastLine(of: justified, width: width)
            #expect(line.ink.upperBound - line.ink.lowerBound < width / 2, "The last line must be short")

            let gap = isRTL ? width - line.ink.upperBound : line.ink.lowerBound
            #expect(abs(gap - line.sideBearing) < 1,
                    "ink gap \(gap), glyph side bearing \(line.sideBearing), layout rect \(line.layoutRect)")

            // The same paragraph with plain one-sided alignment is the control.
            let aligned = NSMutableAttributedString(attributedString: justified)
            let style = NSMutableParagraphStyle()
            style.baseWritingDirection = isRTL ? .rightToLeft : .leftToRight
            style.alignment = isRTL ? .right : .left
            aligned.addAttribute(.paragraphStyle, value: style,
                                 range: NSRange(location: 0, length: aligned.length))
            let control = try lastLine(of: aligned, width: width)
            #expect(abs(line.ink.lowerBound - control.ink.lowerBound) < 1)
            #expect(abs(line.ink.upperBound - control.ink.upperBound) < 1)
        }
    }

    private struct DrawnLine {
        /// Horizontal extent of the visible pixels, in container points.
        let ink: ClosedRange<CGFloat>
        /// Empty space the first letter's own glyph leaves on the reading side.
        let sideBearing: CGFloat
        let layoutRect: CGRect
    }

    private func lastLine(of text: NSAttributedString, width: CGFloat) throws -> DrawnLine {
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width, height: 10_000))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        manager.ensureLayout(for: container)
        var glyphs = NSRange()
        let fragment = manager.lineFragmentRect(
            forGlyphAt: manager.numberOfGlyphs - 1, effectiveRange: &glyphs)
        #expect(glyphs.location > 0, "The fixture must wrap")

        // Draw with a margin so that ink outside the container is seen too.
        let margin: CGFloat = 20, scale: CGFloat = 4
        let columns = Int((width + 2 * margin) * scale), rows = Int(ceil(fragment.height) * scale)
        let context = try #require(CGContext(
            data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: 0, y: CGFloat(rows))
        context.scaleBy(x: scale, y: -scale)
        UIGraphicsPushContext(context)
        manager.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: margin, y: -fragment.minY))
        UIGraphicsPopContext()
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let inked = (0..<columns).filter { column in
            (0..<rows).contains { pixels[$0 * context.bytesPerRow + column * 4 + 3] > 64 }
        }
        let first = try #require(inked.first), last = try #require(inked.last)

        // Layout has replaced the font where the original lacks the script.
        let character = manager.characterIndexForGlyph(at: glyphs.location)
        let font = try #require(storage.attribute(
            .font, at: character, effectiveRange: nil) as? UIFont) as CTFont
        var glyph = manager.cgGlyph(at: glyphs.location)
        var advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
        let box = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
        let style = text.attribute(.paragraphStyle, at: character, effectiveRange: nil) as? NSParagraphStyle
        return DrawnLine(
            ink: (CGFloat(first) / scale - margin)...(CGFloat(last + 1) / scale - margin),
            sideBearing: style?.baseWritingDirection == .rightToLeft ? advance.width - box.maxX : box.minX,
            layoutRect: manager.boundingRect(forGlyphRange: glyphs, in: container))
    }

    @Test func chapterStartKeepsDirectionOnHeadingAndDropCap() throws {
        let heading = "Chapter 1."
        let result = TXTAttributedStringBuilder.buildChapterStart(
            text: "\(heading)\n\(english)", config: TXTViewConfig(),
            headingLineLength: (heading as NSString).length)
        let title = try style(result, at: heading)
        #expect(title.alignment == .center)
        #expect(title.baseWritingDirection == .leftToRight)
        let body = try style(result, at: "The quick")
        #expect(body.firstLineHeadIndent > 0)
        #expect(body.baseWritingDirection == .leftToRight)
    }

    // MARK: - Markdown

    @Test func markdownBlocksFollowTheirContent() throws {
        let markdown = "# Title\n\nBody text\n\n- item\n\n1. פריט\n\n> ציטוט\n\n```\n// הערה\n```\n"
        let result = MDAttributedStringRenderer.render(
            text: markdown, config: .default).renderedAttributedString
        for needle in ["Title", "Body text", "\u{2022} item"] {
            let value = try style(result, at: needle)
            #expect(value.baseWritingDirection == .leftToRight)
            #expect(value.alignment == .left)
        }
        for needle in ["1. פריט", "ציטוט"] {
            let value = try style(result, at: needle)
            #expect(value.baseWritingDirection == .rightToLeft)
            #expect(value.alignment == .right)
        }
        #expect(try style(result, at: "ציטוט").headIndent == 20)
        #expect(try style(result, at: "// הערה").baseWritingDirection == .leftToRight)
    }

    // MARK: - Bilingual

    @Test func translationHasItsOwnDirection() throws {
        let source = TXTAttributedStringBuilder.build(text: "Hello world", config: TXTViewConfig())
        let result = BilingualAttributedStringComposer.compose(
            sourceAttributed: source, sourceParagraphRanges: [0..<11],
            translatedSegments: ["שלום עולם"]).attributedString
        #expect(try style(result, at: "Hello").baseWritingDirection == .leftToRight)
        #expect(try style(result, at: "שלום").baseWritingDirection == .rightToLeft)
    }

    // MARK: - Paging

    @Test @MainActor func pageOrderFollowsTheBookNotItsFirstParagraph() {
        let coordinator = NativeTextPagedView.Coordinator()
        let hebrewBook = "Genesis\n" + Array(repeating: hebrew, count: 6).joined(separator: "\n")
        let englishBook = "בראשית\n" + Array(repeating: english, count: 6).joined(separator: "\n")
        #expect(coordinator.direction(for: hebrewBook))
        #expect(!coordinator.direction(for: englishBook))
    }

    @Test @MainActor func directionDoesNotMovePageBoundaries() {
        let text = Array(repeating: english, count: 40).joined(separator: "\n")
        let directed = TXTAttributedStringBuilder.build(text: text, config: TXTViewConfig())
        let natural = NSMutableAttributedString(attributedString: directed)
        let plain = NSMutableParagraphStyle()
        plain.lineSpacing = TXTViewConfig().lineSpacing
        plain.alignment = .justified
        natural.addAttribute(.paragraphStyle, value: plain,
                             range: NSRange(location: 0, length: natural.length))
        let size = CGSize(width: 300, height: 400)
        let first = NativeTextPaginator().paginateAttributed(attributedText: directed, viewportSize: size)
        let second = NativeTextPaginator().paginateAttributed(attributedText: natural, viewportSize: size)
        #expect(first.count > 1)
        #expect(first.map(\.charRange) == second.map(\.charRange))
    }
}
#endif
