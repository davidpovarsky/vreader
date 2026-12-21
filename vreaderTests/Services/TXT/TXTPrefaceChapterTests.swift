// Purpose: The chapter inserted before the first detected heading is shown with
// a localized title, while saved indexes keep a stable marker.

import Testing
import Foundation
@testable import vreader

@Suite("TXT inserted preface")
struct TXTPrefaceChapterTests {

    private let body = "这是一段足够长的内容，用来模拟真实小说的段落内容，不会被任何章节规则匹配到。"

    private func index(_ text: String) throws -> TXTChapterIndex {
        let rule = try #require(TXTTocRuleEngine.detectBestRule(
            text: text, rules: TXTTocRuleEngine.defaultRules))
        return TXTService.buildChapterIndexFromFullText(
            fullText: text as NSString, totalBytes: Int64(text.utf8.count),
            encodingName: "UTF-8", rule: rule)
    }

    @Test func insertedPrefaceIsFlaggedAndLocalized() throws {
        let chapters = try index("\(body)\n第一章 标题\n\(body)\n第二章 后续\n\(body)").chapters
        let first = try #require(chapters.first)
        #expect(first.isInsertedPreface == true)
        #expect(first.isPreface)
        #expect(first.displayTitle == String(localized: "Preface"))
        #expect(first.displayTitle != TXTChapter.prefaceMarker)
        #expect(chapters.dropFirst().allSatisfy { !$0.isPreface && $0.displayTitle == $0.title })
    }

    @Test func bookThatStartsWithAHeadingHasNoPreface() throws {
        let first = try #require(try index("第一章 标题\n\(body)\n第二章 后续\n\(body)").chapters.first)
        #expect(!first.isPreface)
        #expect(first.displayTitle == first.title)
    }

    @Test func realHeadingEqualToTheMarkerKeepsItsText() {
        let real = TXTChapter(index: 0, title: TXTChapter.prefaceMarker,
                              startByte: 0, endByte: 9, isInsertedPreface: false)
        #expect(!real.isPreface)
        #expect(real.displayTitle == TXTChapter.prefaceMarker)
    }

    /// Indexes saved by earlier builds have only the marker title.
    @Test func indexSavedWithoutTheFlagStillLoads() throws {
        let json = """
        {"chapters":[
          {"index":0,"title":"\(TXTChapter.prefaceMarker)","startByte":0,"endByte":10,"globalStartUTF16":0,"textLengthUTF16":10},
          {"index":1,"title":"Chapter 1","startByte":10,"endByte":20,"globalStartUTF16":10,"textLengthUTF16":10}
        ],"totalBytes":20,"detectedEncoding":"UTF-8","totalTextLengthUTF16":20}
        """
        let loaded = try JSONDecoder().decode(TXTChapterIndex.self, from: Data(json.utf8))
        #expect(loaded.chapters[0].isInsertedPreface == nil)
        #expect(loaded.chapters[0].displayTitle == String(localized: "Preface"))
        #expect(loaded.chapters[1].displayTitle == "Chapter 1")
    }
}
