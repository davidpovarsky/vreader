#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr paged paragraph continuation geometry")
@MainActor
struct ReadrNativePageContinuationTests {
    @Test func longDecoratedParagraphFitsEveryActualNativeTextView() throws {
        let text = String(repeating: "Decorated opening paragraph שלום with a long continuation. ", count: 160)
        let style = NSMutableParagraphStyle()
        style.firstLineHeadIndent = 144
        style.headIndent = 18
        style.paragraphSpacingBefore = 42
        style.lineSpacing = 3
        let attributed = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 19), .paragraphStyle: style,
        ])
        let size = CGSize(width: 240, height: 210)
        let pages = NativeTextPaginator().paginateAttributed(attributedText: attributed, viewportSize: size)
        #expect(pages.count > 2)
        for page in pages {
            let view = HighlightableTextView()
            view.frame = CGRect(origin: .zero, size: size)
            view.isScrollEnabled = false
            view.textContainerInset = .zero
            view.textContainer.lineFragmentPadding = 0
            let slice = NativeTextPagedView.pageSlice(attributed, range: page.charRange)
            view.setSourceText(slice)
            view.layoutIfNeeded()
            view.layoutManager.ensureLayout(for: view.textContainer)
            #expect(slice.string == (text as NSString).substring(with: page.charRange))
            let glyphs = view.layoutManager.glyphRange(for: view.textContainer)
            #expect(view.layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil).length == slice.length)
            let lastGlyph = try #require(glyphs.length > 0 ? NSRange(location: NSMaxRange(glyphs) - 1, length: 1) : nil)
            let lastRect = view.layoutManager.boundingRect(forGlyphRange: lastGlyph, in: view.textContainer)
            #expect(lastRect.maxY <= size.height + 0.5, "Page \(page.pageIndex) clips its final glyph")
            if page.pageIndex > 0 {
                let continuation = try #require(slice.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
                #expect(continuation.firstLineHeadIndent == style.headIndent)
                #expect(continuation.paragraphSpacingBefore == 0)
            }
        }
    }

    @Test func genuineParagraphStartsKeepTheirOriginalDecoration() throws {
        let style = NSMutableParagraphStyle()
        style.firstLineHeadIndent = 60
        style.paragraphSpacingBefore = 24
        let text = NSAttributedString(string: "First paragraph.\nSecond paragraph.", attributes: [.paragraphStyle: style])
        let range = (text.string as NSString).range(of: "Second paragraph.")
        let slice = NativeTextPagedView.pageSlice(text, range: range)
        let actual = try #require(slice.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(actual.firstLineHeadIndent == 60)
        #expect(actual.paragraphSpacingBefore == 24)
        #expect(slice.string == "Second paragraph.")
    }
}
#endif
