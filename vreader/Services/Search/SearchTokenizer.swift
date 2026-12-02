// Purpose: Text tokenizer for search indexing — splits text into tokens with UTF-16 offsets.
// Used by SearchIndexStore to build the token span map.
//
// Key decisions:
// - Splits on non-alphanumeric boundaries (whitespace, punctuation).
// - Each token is normalized via SearchTextNormalizer.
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

    /// Splits text into tokens with normalized forms and UTF-16 offsets.
    /// Uses Character-level iteration to correctly handle surrogate pairs (non-BMP).
    /// CJK characters are emitted as individual tokens (one per character)
    /// to match the FTS5 indexing behavior after CJK segmentation.
    static func tokenize(_ text: String) -> [IndexedToken] {
        var tokens: [IndexedToken] = []
        var utf16Offset = 0
        var currentTokenStart: Int?
        var currentTokenChars: [Character] = []

        for char in text {
            let charUTF16Length = char.utf16.count
            let isAlphanumeric = char.isLetter || char.isNumber
            let isCJK = SearchTextNormalizer.isCJKCharacter(char)

            if isCJK {
                // Flush any accumulated non-CJK token first
                if let start = currentTokenStart {
                    let tokenText = String(currentTokenChars)
                    let normalized = SearchTextNormalizer.normalize(tokenText)
                    if !normalized.isEmpty {
                        tokens.append(IndexedToken(
                            normalized: normalized,
                            startUTF16: start,
                            endUTF16: utf16Offset
                        ))
                    }
                    currentTokenStart = nil
                    currentTokenChars.removeAll()
                }
                // Emit CJK character as its own token
                let normalized = SearchTextNormalizer.normalize(String(char))
                if !normalized.isEmpty {
                    tokens.append(IndexedToken(
                        normalized: normalized,
                        startUTF16: utf16Offset,
                        endUTF16: utf16Offset + charUTF16Length
                    ))
                }
            } else if isAlphanumeric {
                if currentTokenStart == nil {
                    currentTokenStart = utf16Offset
                }
                currentTokenChars.append(char)
            } else {
                if let start = currentTokenStart {
                    let tokenText = String(currentTokenChars)
                    let normalized = SearchTextNormalizer.normalize(tokenText)
                    if !normalized.isEmpty {
                        tokens.append(IndexedToken(
                            normalized: normalized,
                            startUTF16: start,
                            endUTF16: utf16Offset
                        ))
                    }
                    currentTokenStart = nil
                    currentTokenChars.removeAll()
                }
            }
            utf16Offset += charUTF16Length
        }

        // Flush trailing token
        if let start = currentTokenStart {
            let tokenText = String(currentTokenChars)
            let normalized = SearchTextNormalizer.normalize(tokenText)
            if !normalized.isEmpty {
                tokens.append(IndexedToken(
                    normalized: normalized,
                    startUTF16: start,
                    endUTF16: utf16Offset
                ))
            }
        }

        return tokens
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
