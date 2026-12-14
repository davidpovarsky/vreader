#if canImport(UIKit)
import Foundation
import NaturalLanguage

@MainActor
final class TTSHighlightCoordinator {
    static func tokenizeSentences(in text: String) -> [NSRange] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var ranges: [NSRange] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { tokenRange, _ in
            let nsRange = NSRange(tokenRange, in: text)
            ranges.append(nsRange)
            return true
        }
        return ranges
    }

}
#endif
