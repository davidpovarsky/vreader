// Purpose: Native TXT/Markdown paragraphs take direction and alignment from
// their content, independently of the interface language, without changing the
// text, its offsets or its page boundaries.

#if canImport(UIKit)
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

    @Test func firstStrongCharacterDecides() {
        #expect(ReaderParagraphDirection.firstStrong(in: "Hello") == .leftToRight)
        #expect(ReaderParagraphDirection.firstStrong(in: "שלום") == .rightToLeft)
        #expect(ReaderParagraphDirection.firstStrong(in: "مرحبا") == .rightToLeft)
        #expect(ReaderParagraphDirection.firstStrong(in: "第一章") == .leftToRight)
        #expect(ReaderParagraphDirection.firstStrong(in: "\u{2022} 12. \u{201C}שלום\u{201D} hello") == .rightToLeft)
        #expect(ReaderParagraphDirection.firstStrong(in: "3) Hello שלום") == .leftToRight)
        #expect(ReaderParagraphDirection.firstStrong(in: "* * * 12 \u{2014} \u{0661}") == nil)
        #expect(ReaderParagraphDirection.firstStrong(in: "") == nil)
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
    /// side of the interface language.
    @Test func lastJustifiedLineSitsOnTheReadingSide() {
        let width: CGFloat = 300
        // A line separator makes the last line short in the same paragraph.
        for (text, isRTL) in [(english + "\u{2028}end", false), (hebrew + "\u{2028}סוף", true)] {
            let storage = NSTextStorage(attributedString:
                TXTAttributedStringBuilder.build(text: text, config: TXTViewConfig()))
            let manager = NSLayoutManager()
            let container = NSTextContainer(size: CGSize(width: width, height: 10_000))
            container.lineFragmentPadding = 0
            storage.addLayoutManager(manager)
            manager.addTextContainer(container)
            manager.ensureLayout(for: container)
            var line = NSRange()
            _ = manager.lineFragmentRect(forGlyphAt: manager.numberOfGlyphs - 1, effectiveRange: &line)
            let rect = manager.boundingRect(forGlyphRange: line, in: container)
            #expect(line.location > 0, "The fixture must wrap")
            #expect(rect.width < width - 10, "The last line must be short")
            if isRTL {
                #expect(abs(rect.maxX - width) < 2)
            } else {
                #expect(abs(rect.minX) < 2)
            }
        }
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
