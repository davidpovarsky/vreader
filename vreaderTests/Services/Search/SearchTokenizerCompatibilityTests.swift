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

    @Test func asciiCaseFoldingRetainsControlAndPunctuationBoundaries() {
        assertTokens("ABCxyz 0123_A-Z", [
            ("abcxyz", 0, 6), ("0123", 7, 11), ("a", 12, 13), ("z", 14, 15)
        ])
        assertTokens("A\u{0000}\u{05B0}B\u{001F}\u{05C7}C\u{007F}D", [
            ("a", 0, 1), ("b", 3, 4), ("c", 6, 7), ("d", 8, 9)
        ])
    }

    @Test func allHebrewMarksDisappearButOnlyAttachedMarksExtendTheSpan() {
        let marks = String(String.UnicodeScalarView(
            (0x0590...0x05FF).compactMap(UnicodeScalar.init)
                .filter { $0.properties.generalCategory == .nonspacingMark }))
        assertTokens(marks, [])
        assertTokens(marks + "א", [("א", marks.utf16.count, marks.utf16.count + 1)])
        assertTokens("א" + marks, [("א", 0, marks.utf16.count + 1)])
        assertTokens("A" + marks + "B", [("ab", 0, marks.utf16.count + 2)])
    }

    @Test func hebrewPunctuationSeparatesTokensWithoutEnteringTheirSpans() {
        assertTokens("אב׳גד״הו־זח׀טיכ׃למ׆נן", [
            ("אב", 0, 2), ("גד", 3, 5), ("הו", 6, 8), ("זח", 9, 11),
            ("טיכ", 12, 15), ("למ", 16, 18), ("נן", 19, 21)
        ])
    }

    @Test func hebrewYodTriangleAndYiddishLigaturesRemainLetters() {
        assertTokens("\u{05EF} \u{05F0}\u{05F1}\u{05F2}", [
            ("\u{05EF}", 0, 1), ("\u{05F0}\u{05F1}\u{05F2}", 2, 5)
        ])
    }

    @Test func unsupportedScalarAfterEligiblePrefixRetainsTheMappedPath() {
        assertTokens("AB😀שָ", [("ab", 0, 2), ("ש", 4, 6)])
        assertTokens("AB™C", [("abtmc", 0, 4)])
        assertTokens("A½B", [("a1", 0, 2), ("2b", 1, 3)])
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
