// Purpose: Pure function that highlights query matches in a snippet string
// by applying bold styling to matched portions via AttributedString.
//
// Key decisions:
// - Case-insensitive matching.
// - Multi-word queries split by whitespace; each word highlighted independently.
// - Regex special characters in query are escaped (literal matching).
// - FTS5 <b>...</b> tags stripped before highlighting.
// - Returns plain AttributedString when query is empty or has no matches.
//
// @coordinates-with SearchResultRow.swift

import Foundation
import SwiftUI

/// Highlights query matches within a snippet using bold AttributedString runs.
enum HighlightedSnippet {

    /// Native PDFKit snippets are raw text, not FTS5 markup. Emphasize
    /// only the verified raw quote (with the same whitespace collapse as
    /// the snippet); never remove literal angle brackets or use FTS tokens.
    static func highlightRawPDF(snippet: String, quote: String, baseFont: Font = .body) -> AttributedString {
        let needle = quote.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let source = snippet as NSString
        let matches = ReadrPDFSearchRanges.ranges(of: needle, in: snippet, normalized: false)
        var cursor = snippet.startIndex
        var result = AttributedString()
        for hit in matches {
            let composed = source.rangeOfComposedCharacterSequences(for: hit)
            guard let range = Range(composed, in: snippet), range.lowerBound >= cursor else { continue }
            result.append(AttributedString(String(snippet[cursor..<range.lowerBound])))
            var bold = AttributedString(String(snippet[range]))
            bold.font = baseFont.bold()
            result.append(bold)
            cursor = range.upperBound
        }
        result.append(AttributedString(String(snippet[cursor...])))
        return result
    }


    /// Returns an `AttributedString` with all occurrences of `query` in `snippet` bolded.
    static func highlight(
        snippet: String,
        query: String,
        baseFont: Font = .body
    ) -> AttributedString {
        let cleaned = snippet
            .replacingOccurrences(of: "<b>", with: "")
            .replacingOccurrences(of: "</b>", with: "")

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedQuery.isEmpty, !cleaned.isEmpty else {
            return AttributedString(cleaned)
        }

        // Split query into individual words and highlight each independently.
        // This ensures "foo bar" highlights both "foo" and "bar" even when the
        // exact phrase doesn't appear as a contiguous substring.
        let words = trimmedQuery.split(whereSeparator: { $0.isWhitespace })
            .map { String($0) }
            .filter { !$0.isEmpty }

        guard !words.isEmpty else {
            return AttributedString(cleaned)
        }

        // Build alternation pattern: word1|word2|...
        let escapedWords = words.map(pattern(for:))
        let pattern = escapedWords.joined(separator: "|")

        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: .caseInsensitive
        ) else {
            return AttributedString(cleaned)
        }

        let nsRange = NSRange(cleaned.startIndex..., in: cleaned)
        let matches = regex.matches(in: cleaned, range: nsRange)

        guard !matches.isEmpty else {
            return AttributedString(cleaned)
        }

        var result = AttributedString()
        var currentIndex = cleaned.startIndex

        for match in matches {
            guard let matchRange = Range(match.range, in: cleaned) else { continue }

            if currentIndex < matchRange.lowerBound {
                let before = String(cleaned[currentIndex..<matchRange.lowerBound])
                result.append(AttributedString(before))
            }

            let matchedText = String(cleaned[matchRange])
            var boldAttr = AttributedString(matchedText)
            boldAttr.font = baseFont.bold()
            result.append(boldAttr)

            currentIndex = matchRange.upperBound
        }

        if currentIndex < cleaned.endIndex {
            let remaining = String(cleaned[currentIndex...])
            result.append(AttributedString(remaining))
        }

        return result
    }

    /// The search finds a pointed word from its bare letters (הַיּוֹצֵא for היוצא), so the marking has to
    /// as well: vowel points and accents may follow any letter.
    private static func pattern(for word: String) -> String {
        let bare = word.unicodeScalars.filter { !$0.properties.isDiacritic || $0.isASCII }
        let exact = NSRegularExpression.escapedPattern(for: word)
        guard !bare.isEmpty else { return exact }
        let loose = bare
            .map { NSRegularExpression.escapedPattern(for: String($0)) + "\\p{M}*" }
            .joined()
        return "\(loose)|\(exact)"
    }
}
