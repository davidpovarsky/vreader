#if canImport(UIKit)
import Foundation

/// Keeps the exact source plus the existing reader's sentence tokenizer. No
/// normalized copy is used for offsets, speech, or source navigation.
@MainActor
struct ReadrNarrationCursor {
    let text: String
    let context: ReadrNarrationSourceContext
    let lengthUTF16: Int
    private let sentences: [NSRange]
    private let chapters: [ReadrNarrationChapter]

    init(text: String, context: ReadrNarrationSourceContext) {
        self.text = text
        self.context = context
        let length = text.utf16.count
        lengthUTF16 = length
        sentences = TTSHighlightCoordinator.tokenizeSentences(in: text)
        chapters = context.chapters.filter {
            $0.rangeUTF16.lowerBound >= 0 && !$0.rangeUTF16.isEmpty
                && $0.rangeUTF16.upperBound <= length
                && Range(NSRange(location: $0.rangeUTF16.lowerBound,
                    length: $0.rangeUTF16.count), in: text) != nil
        }.sorted { $0.rangeUTF16.lowerBound < $1.rangeUTF16.lowerBound }
    }

    func sentence(at offset: Int) -> String {
        guard let index = sentenceIndex(at: offset) else { return "" }
        return (text as NSString).substring(with: sentences[index])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func sentenceRange(at offset: Int) -> NSRange? {
        sentenceIndex(at: offset).map { sentences[$0] }
    }

    func adjacentSentenceOffset(from offset: Int, forward: Bool) -> Int? {
        guard let index = sentenceIndex(at: offset) else { return nil }
        let next = index + (forward ? 1 : -1)
        guard sentences.indices.contains(next) else { return nil }
        return sentences[next].location
    }

    func chapter(at offset: Int) -> ReadrNarrationChapter? {
        chapters.first { $0.rangeUTF16.contains(offset) }
            ?? (offset == lengthUTF16 && chapters.last?.rangeUTF16.upperBound == lengthUTF16
                ? chapters.last : nil)
    }

    func progress(at offset: Int) -> Double {
        let range = chapter(at: offset)?.rangeUTF16 ?? (0..<lengthUTF16)
        guard !range.isEmpty else { return 0 }
        return min(max(Double(offset - range.lowerBound) / Double(range.count), 0), 1)
    }

    func documentOffset(local: Int) -> Int? {
        guard let base = context.documentOffsetUTF16, base >= 0, base != NSNotFound,
              local >= 0, local <= lengthUTF16 else { return nil }
        let value = base.addingReportingOverflow(local)
        return value.overflow ? nil : value.partialValue
    }

    private func sentenceIndex(at offset: Int) -> Int? {
        guard !sentences.isEmpty else { return nil }
        var lower = 0, upper = sentences.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if NSMaxRange(sentences[middle]) <= offset { lower = middle + 1 }
            else { upper = middle }
        }
        return min(lower, sentences.count - 1)
    }
}
#endif
