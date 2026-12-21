// Purpose: Chapter titles made up by the app (the inserted preface and the parts
// of a text without headings) are shown localized, while saved indexes stay raw.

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

    // MARK: - Generated titles

    @Test func textWithoutHeadingsGetsLocalizedTitles() throws {
        let long = String(repeating: body + "\n\n", count: 3_000)
        let index = TXTService.buildChapterIndexFromFullText(
            fullText: long as NSString, totalBytes: Int64(long.utf8.count),
            encodingName: "UTF-8", rule: nil)
        #expect(index.chapters.count > 1)
        for chapter in index.chapters {
            #expect(chapter.title == "Chapter \(chapter.index + 1)")
            #expect(chapter.isGeneratedTitle == true)
            #expect(chapter.displayTitle == String(localized: "Chapter \(String(chapter.index + 1))"))
        }
        let short = TXTService.buildChapterIndexFromFullText(
            fullText: body as NSString, totalBytes: 100, encodingName: "UTF-8", rule: nil)
        #expect(short.chapters.map(\.isGeneratedTitle) == [true])
    }

    @Test func hebrewCatalogTranslatesTheGeneratedTitle() throws {
        let path = try #require(Bundle.main.path(forResource: "he", ofType: "lproj"))
        let hebrew = try #require(Bundle(path: path))
        #expect(hebrew.localizedString(forKey: "Chapter %@", value: nil, table: nil) == "פרק %@")
        #expect(hebrew.localizedString(forKey: "Preface", value: nil, table: nil) == "הקדמה")
    }

    @Test func detectedEnglishHeadingIsNotAGeneratedTitle() throws {
        let prose = "It was a bright cold day in April, and the clocks were striking thirteen."
        let chapters = try index("Chapter 1\n\(prose)\nChapter 2\n\(prose)").chapters
        #expect(chapters.map(\.title) == ["Chapter 1", "Chapter 2"])
        for chapter in chapters {
            #expect(chapter.isGeneratedTitle != true)
            #expect(chapter.displayTitle == chapter.title)
            #expect(chapter.displayTitle(bodyStart: "\(chapter.title)\n\(prose)") == chapter.title)
        }
    }

    /// Without flags only the chapter text tells a heading from a made-up title.
    @Test func savedIndexWithoutFlagsUsesTheChapterText() {
        let chapter = TXTChapter(index: 0, title: "Chapter 1", startByte: 0, endByte: 9)
        let localized = String(localized: "Chapter \(String(1))")
        #expect(chapter.displayTitle(bodyStart: "\u{FEFF}\n  Chapter 1: Dawn\nText") == "Chapter 1")
        #expect(chapter.displayTitle(bodyStart: body) == localized)
        #expect(chapter.displayTitle(bodyStart: nil) == "Chapter 1")
        let shifted = TXTChapter(index: 1, title: "Chapter 1", startByte: 0, endByte: 9)
        #expect(shifted.displayTitle(bodyStart: body) == "Chapter 1")
        let marker = TXTChapter(index: 0, title: TXTChapter.prefaceMarker, startByte: 0, endByte: 9)
        #expect(marker.displayTitle(bodyStart: "\(TXTChapter.prefaceMarker)\n\(body)") == TXTChapter.prefaceMarker)
        #expect(marker.displayTitle(bodyStart: body) == String(localized: "Preface"))
    }
}
