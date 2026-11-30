import Foundation
import Testing
@testable import vreader

@Suite("Readr narration literal quote uniqueness")
struct ReadrNarrationQuoteTests {
    @Test(arguments: [("a a", "a a a"), ("aaa", "aaaa")])
    func overlappingMatchesAreAmbiguous(quote: String, text: String) {
        #expect(ReadrNarrationQuote.uniqueOffset(quote, in: text, before: nil, after: nil) == nil)
    }

    @Test func contextCanDisambiguateAnOverlappingMatch() {
        #expect(ReadrNarrationQuote.uniqueOffset("a a", in: "a a a", before: "a ", after: nil) == 2)
    }

    @Test func canonicalEquivalenceDoesNotManufactureAnExactUTF16Match() {
        #expect(ReadrNarrationQuote.uniqueOffset("é", in: "e\u{301}", before: nil, after: nil) == nil)
        #expect(ReadrNarrationQuote.uniqueOffset("e\u{301}", in: "é e\u{301}", before: nil, after: nil) == 2)
    }
}
