// Purpose: Bridges TTS playback position to text highlighting and auto-scroll.
// Observes TTSService.currentOffsetUTF16 and maps word positions to sentence
// ranges, then updates TextReaderUIState for visual highlighting and scrolling.
//
// Key decisions:
// - Sentence tokenization via NLTokenizer (robust for CJK, Latin, mixed text).
// - Updates highlightRange (for HighlightableTextView rendering).
// - Updates scrollToOffset (for TXTTextViewBridge auto-scroll).
// - TXT/MD only — EPUB/PDF deferred (they use web views, not TextKit).
// - Operates on @MainActor since both TTSService and TextReaderUIState are @MainActor.
//
// @coordinates-with: TTSService.swift, TextReaderUIState.swift,
//   TXTReaderContainerView.swift, MDReaderContainerView.swift

#if canImport(UIKit)
import Foundation
import NaturalLanguage

/// Coordinates TTS playback position with text highlighting and auto-scroll.
/// Feature #40 (sentence highlight) and #41 (auto-scroll).
@MainActor
final class TTSHighlightCoordinator {

    private let ttsService: TTSService
    private let uiState: TextReaderUIState

    /// Full source text (UTF-16) for sentence boundary detection.
    private var sourceText: String?
    private var sourceOffsetUTF16 = 0
    /// Cached sentence ranges (UTF-16 NSRange) for the current source text.
    private var sentenceRanges: [NSRange] = []

    init(ttsService: TTSService, uiState: TextReaderUIState) {
        self.ttsService = ttsService
        self.uiState = uiState
    }

    /// Sets the source text and pre-computes sentence boundaries.
    /// Can be called eagerly or lazily (see ensureConfigured).
    func configure(text: String, sourceOffset: Int = 0) {
        guard sourceOffset >= 0, sourceOffset != NSNotFound,
              !sourceOffset.addingReportingOverflow(text.utf16.count).overflow else {
            sourceText = nil
            sentenceRanges = []
            clearHighlight()
            return
        }
        sourceText = text
        sourceOffsetUTF16 = sourceOffset
        sentenceRanges = Self.tokenizeSentences(in: text).map {
            NSRange(location: sourceOffset + $0.location, length: $0.length)
        }
    }

    /// Lazily configures with the given text if not already configured.
    /// Called on first TTS position update to defer the O(n) tokenization
    /// from book open to TTS start (performance fix).
    func ensureConfigured(text: String, sourceOffset: Int = 0) {
        if let sourceText, sourceOffsetUTF16 == sourceOffset,
           Self.hasIdenticalSource(sourceText, text) { return }
        configure(text: text, sourceOffset: sourceOffset)
    }

    /// Most position updates reuse the same immutable String storage, so its
    /// buffer identity avoids scanning a long book for each spoken word. When
    /// storage differs, compare actual code units rather than Swift's Unicode
    /// equivalence (which can hide a different UTF16 range).
    private static func hasIdenticalSource(_ lhs: String, _ rhs: String) -> Bool {
        if let nested = lhs.utf8.withContiguousStorageIfAvailable({ left in
            rhs.utf8.withContiguousStorageIfAvailable { right in
                guard left.count == right.count else { return false }
                if left.baseAddress == right.baseAddress { return true }
                return left.elementsEqual(right)
            }
        }), let result = nested { return result }
        if (lhs as NSString) === (rhs as NSString) { return true }
        return lhs.utf16.elementsEqual(rhs.utf16)
    }

    /// Called when TTS position updates (e.g., from an observation or onChange).
    /// Maps the word-level offset to a sentence range and updates UI state.
    func updateHighlight(offset: Int) {
        guard ttsService.state == .speaking else {
            clearHighlight()
            return
        }
        guard let range = sentenceRange(containing: offset) else { clearHighlight(); return }

        // Feature #40: highlight the current sentence
        uiState.highlightRange = range
        uiState.highlightIsTemporary = true

        // Feature #41: auto-scroll to keep the sentence visible
        uiState.scrollToOffset = range.location
    }

    /// Clears TTS highlight when playback stops or pauses.
    func clearHighlight() {
        if uiState.highlightIsTemporary {
            uiState.highlightRange = nil
        }
    }

    // MARK: - Sentence Detection

    /// Returns the sentence NSRange (UTF-16) containing the given UTF-16 offset.
    func sentenceRange(containing utf16Offset: Int) -> NSRange? {
        // Binary search for the sentence containing this offset
        var lo = 0, hi = sentenceRanges.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let range = sentenceRanges[mid]
            if utf16Offset < range.location {
                hi = mid - 1
            } else if utf16Offset >= range.location + range.length {
                lo = mid + 1
            } else {
                return range
            }
        }
        return nil
    }

    /// Tokenizes text into sentence ranges using NLTokenizer.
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
