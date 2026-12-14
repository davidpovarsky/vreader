// Purpose: Text tokenizer for search indexing — splits text into tokens with UTF-16 offsets.
// Used by SearchIndexStore to build the token span map.
//
// Key decisions:
// - Splits on non-alphanumeric boundaries (whitespace, punctuation).
// - Normalize before classification, keeping original ranges through expansions.
// - Returns UTF-16 code unit offsets matching NSString/UITextView semantics.
// - Handles surrogate pairs correctly by operating on UTF16View indices.
//
// @coordinates-with SearchIndexStore.swift, SearchTextNormalizer.swift

import Foundation

/// A token with its normalized form and UTF-16 position in the source text.
struct IndexedToken: Sendable {
    let normalized: String
    let startUTF16: Int
    let endUTF16: Int
}

/// Tokenizes text for search indexing with UTF-16 offset tracking.
enum SearchTokenizer {

    /// Classifies the normalized stream, while every emitted bound refers to
    /// the original text. Compatibility expansions may share an original range.
    static func tokenize(_ text: String) -> [IndexedToken] {
        if let tokens = tokenizeASCIIAndHebrew(text) { return tokens }
        let normalized = normalizedTextWithOrigins(text)
        var tokens: [IndexedToken] = []
        var utf16Offset = 0
        var originCursor = 0
        var currentTokenStart: Int?
        var currentTokenEnd = 0
        var currentToken = ""

        func flush() {
            if let start = currentTokenStart {
                tokens.append(IndexedToken(
                    normalized: currentToken.precomposedStringWithCanonicalMapping,
                    startUTF16: start, endUTF16: currentTokenEnd))
            }
            currentTokenStart = nil
            currentTokenEnd = 0
            currentToken.removeAll(keepingCapacity: true)
        }

        for char in normalized.text {
            let end = utf16Offset + char.utf16.count
            let source = normalized.sourceRange(from: utf16Offset, to: end,
                cursor: &originCursor)
            if SearchTextNormalizer.isCJKCharacter(char) {
                flush()
                // Match the canonical bytes stored in FTS, including Hangul
                // clusters that rejoined only after diacritic folding.
                tokens.append(IndexedToken(
                    normalized: String(char).precomposedStringWithCanonicalMapping,
                    startUTF16: source.start, endUTF16: source.end))
            } else if char.isLetter || char.isNumber {
                currentTokenStart = min(currentTokenStart ?? source.start, source.start)
                currentTokenEnd = max(currentTokenEnd, source.end)
                currentToken.append(char)
            } else {
                flush()
            }
            utf16Offset = end
        }
        flush()
        return tokens
    }

    /// ASCII and Hebrew have no compatibility expansions or CJK boundaries.
    /// Fold their scalars directly while retaining attached Hebrew marks in the
    /// source span. Any other scalar keeps the general mapped path unchanged.
    private static func tokenizeASCIIAndHebrew(_ text: String) -> [IndexedToken]? {
        var tokens: [IndexedToken] = []
        var utf16Offset = 0
        var currentTokenStart: Int?
        var currentToken = ""

        func flush() {
            if let start = currentTokenStart {
                tokens.append(IndexedToken(normalized: currentToken,
                    startUTF16: start, endUTF16: utf16Offset))
            }
            currentTokenStart = nil
            currentToken.removeAll(keepingCapacity: true)
        }

        for scalar in text.unicodeScalars {
            let value = scalar.value
            guard value <= 0x7F || (0x0590...0x05FF).contains(value) else {
                return nil
            }
            switch value {
            case 0x30...0x39, 0x61...0x7A, 0x05D0...0x05EA, 0x05EF...0x05F2:
                if currentTokenStart == nil { currentTokenStart = utf16Offset }
                currentToken.unicodeScalars.append(scalar)
            case 0x41...0x5A:
                if currentTokenStart == nil { currentTokenStart = utf16Offset }
                currentToken.unicodeScalars.append(UnicodeScalar(value + 0x20)!)
            case 0x0591...0x05BD, 0x05BF, 0x05C1...0x05C2, 0x05C4...0x05C5, 0x05C7:
                // Marks disappear from the key. Only an active token owns them;
                // leading marks and marks following delimiters have no token.
                break
            default:
                flush()
            }
            // Every eligible scalar is one UTF-16 code unit.
            utf16Offset += 1
        }
        flush()
        return tokens
    }

    /// NFKD can turn separate source graphemes into one composition sequence:
    /// compatibility Jamo ㄱㅏ becomes 가. Resegment the combined decomposition
    /// before normalizing, and resegment again after folding removes marks.
    /// Both maps are temporary for this TextUnit; no growing prefix is folded.
    private static func normalizedTextWithOrigins(_ text: String) -> OriginMappedText {
        var decomposed = OriginMappedText()
        var sourceOffset = 0
        for char in text {
            let end = sourceOffset + char.utf16.count
            decomposed.append(String(char).decomposedStringWithCompatibilityMapping,
                sourceStart: sourceOffset, sourceEnd: end)
            sourceOffset = end
        }

        var normalized = OriginMappedText()
        var decomposedOffset = 0
        var originCursor = 0
        for char in decomposed.text {
            let end = decomposedOffset + char.utf16.count
            let source = decomposed.sourceRange(from: decomposedOffset, to: end,
                cursor: &originCursor)
            normalized.append(SearchTextNormalizer.normalize(String(char)),
                sourceStart: source.start, sourceEnd: source.end)
            decomposedOffset = end
        }
        return normalized
    }

    private struct OriginRun {
        var outputEnd: Int
        let sourceStart: Int
        var sourceEnd: Int
        let isOneToOne: Bool
    }

    /// Runs retain complete source graphemes for expansions and contractions.
    /// Adjacent single-unit mappings coalesce, so ordinary text does not need
    /// an NSRange allocation for every UTF-16 unit in either temporary map.
    private struct OriginMappedText {
        var text = ""
        private var runs: [OriginRun] = []
        private var outputLength = 0

        mutating func append(_ fragment: String, sourceStart: Int, sourceEnd: Int) {
            let length = fragment.utf16.count
            guard length > 0 else { return }
            text.append(fragment)
            outputLength += length
            let isOneToOne = length == 1 && sourceEnd - sourceStart == 1
            if isOneToOne, let last = runs.last, last.isOneToOne,
               last.sourceEnd == sourceStart {
                runs[runs.count - 1].outputEnd = outputLength
                runs[runs.count - 1].sourceEnd = sourceEnd
            } else {
                runs.append(OriginRun(outputEnd: outputLength,
                    sourceStart: sourceStart, sourceEnd: sourceEnd,
                    isOneToOne: isOneToOne))
            }
        }

        func sourceRange(from start: Int, to end: Int,
                         cursor: inout Int) -> (start: Int, end: Int) {
            precondition(start >= 0 && end > start && end <= outputLength)
            while runs[cursor].outputEnd <= start { cursor += 1 }
            var index = cursor
            var sourceStart = Int.max
            var sourceEnd = 0
            while index < runs.count {
                let run = runs[index]
                let outputStart = index == 0 ? 0 : runs[index - 1].outputEnd
                if outputStart >= end { break }
                if run.isOneToOne {
                    sourceStart = min(sourceStart,
                        run.sourceStart + max(start, outputStart) - outputStart)
                    sourceEnd = max(sourceEnd,
                        run.sourceStart + min(end, run.outputEnd) - outputStart)
                } else {
                    sourceStart = min(sourceStart, run.sourceStart)
                    sourceEnd = max(sourceEnd, run.sourceEnd)
                }
                // Keep a shared expansion run until its final unit is read.
                if run.outputEnd >= end { break }
                index += 1
            }
            cursor = index
            return (sourceStart, sourceEnd)
        }
    }

    /// Query phrases and token spans must use the same token boundaries.
    /// Each whitespace-delimited chunk is an FTS phrase; punctuation inside
    /// it (e.g. "readr-page-0017-alpha" or Hebrew maqaf) splits into adjacent
    /// indexed tokens rather than one nonexistent token-span key.
    static func queryTokenGroups(_ query: String) -> [[String]] {
        query.split(whereSeparator: \.isWhitespace)
            .map { tokenize(String($0)).map(\.normalized) }
            .filter { !$0.isEmpty }
    }

    /// Escape the exact token groups used by the offset resolver.
    static func escapeFTS5Query(_ groups: [[String]]) -> String {
        groups.map { tokens in
            let phrase = tokens.joined(separator: " ")
                .replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(phrase)\""
        }.joined(separator: " ")
    }
}
