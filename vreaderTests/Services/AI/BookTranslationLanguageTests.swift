import Foundation
import Testing
@testable import vreader

@Suite("Whole-book translation language")
struct BookTranslationLanguageTests {
    @Test func theBooksBilingualChoiceWins() {
        #expect(BookTranslationLanguage.target(chosen: "French", preferredLanguages: ["he-IL"]) == "French")
    }

    @Test(arguments: [("he-IL", "Hebrew"), ("en-US", "English"), ("ja", "Japanese"), ("zh-Hans-CN", "Chinese")])
    func withoutAChoiceTheAppLanguageIsUsed(_ preferred: String, _ expected: String) {
        #expect(BookTranslationLanguage.target(chosen: nil, preferredLanguages: [preferred]) == expected)
        #expect(BookTranslationLanguage.target(chosen: "", preferredLanguages: [preferred]) == expected)
    }

    @Test func theAppLanguageJoinsTheChoicesOnce() {
        let hebrew = BookTranslationLanguage.options(including: "Hebrew")
        #expect(hebrew.first == "Hebrew" && hebrew.count == BilingualLanguage.all.count + 1)
        #expect(BookTranslationLanguage.options(including: "French").count == BilingualLanguage.all.count)
    }

    @Test func aLanguageIsNamedInTheAppLanguage() {
        #expect(BookTranslationLanguage.displayName(forKey: "Hebrew", locale: Locale(identifier: "he")) == "עברית")
        #expect(BookTranslationLanguage.displayName(forKey: "Klingonese") == "Klingonese")
    }
}
