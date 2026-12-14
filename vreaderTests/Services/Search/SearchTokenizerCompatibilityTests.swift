import Foundation
import Testing
@testable import vreader

@Suite("Search tokenizer compatibility and original offsets")
struct SearchTokenizerCompatibilityTests {
    @Test func fractionExpansionKeepsBothTokensAtTheOriginalGrapheme() {
        assertTokens("½", [("1", 0, 1), ("2", 0, 1)])
    }

    @Test func normalizedTrademarkSymbolRemainsSearchable() {
        assertTokens("™", [("tm", 0, 1)])
    }

    @Test func cjkSquareExpansionUsesOriginalUTF16Bounds() {
        assertTokens("㍿", [("株", 0, 1), ("式", 0, 1), ("会", 0, 1), ("社", 0, 1)])
    }

    @Test func pointedHebrewAndMaqafKeepOriginalBounds() {
        assertTokens("שָׁלוֹם־עוֹלָם", [("שלום", 0, 7), ("עולם", 8, 14)])
    }

    @Test func supplementaryPrefixKeepsOriginalUTF16Bounds() {
        assertTokens("😀 שָׁלוֹם", [("שלום", 3, 10)])
        assertTokens("𠀀書", [("𠀀", 0, 2), ("書", 2, 3)])
    }

    @Test func compatibilityJamoComposeAcrossSourceGraphemes() {
        assertTokens("ㄱㅏ", [("가", 0, 2)])
        assertTokens("😀 ㄱㅏ", [("가", 3, 5)])
        assertTokens("ᄀ\u{301}ᅡ", [("가", 0, 3)])
    }

    @Test func tokensAgreeWithWholeSourceNormalization() {
        for source in ["½", "™", "㍿", "ㄱㅏ", "ᄀ\u{301}ᅡ", "שָׁלוֹם־עוֹלָם"] {
            let original = SearchTokenizer.tokenize(source).map { Array($0.normalized.utf8) }
            let normalized = SearchTokenizer.tokenize(SearchTextNormalizer.normalize(source)).map { Array($0.normalized.utf8) }
            #expect(original == normalized, "Source: \(source)")
        }
    }

    @Test func isolatedHebrewMarksDoNotExtendTokenSourceBounds() {
        assertTokens("\u{05B0}א", [("א", 1, 2)])
        assertTokens("\u{05B0}a", [("a", 1, 2)])
        assertTokens("\u{05B0}\u{0591}", [])
        assertTokens("a\r\n\u{05B0}b", [("a", 0, 1), ("b", 4, 5)])
    }

    @Test func attachedHebrewMarksAndPunctuationKeepExactBounds() {
        assertTokens("a\u{05B0}b", [("ab", 0, 3)])
        assertTokens("אב־\u{05B0}גד", [("אב", 0, 2), ("גד", 4, 6)])
    }

    private func assertTokens(_ text: String, _ expected: [(String, Int, Int)]) {
        let tokens = SearchTokenizer.tokenize(text)
        #expect(tokens.count == expected.count)
        for (token, expected) in zip(tokens, expected) {
            #expect(token.normalized.utf8.elementsEqual(expected.0.utf8))
            #expect(token.startUTF16 == expected.1)
            #expect(token.endUTF16 == expected.2)
        }
    }
}
