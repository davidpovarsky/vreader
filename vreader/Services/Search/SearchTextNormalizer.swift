// Purpose: Text normalization for search indexing and query processing.
// Applies NFKC, case folding, diacritic folding, full-width → half-width,
// and CJK character segmentation.
//
// Key decisions:
// - Uses Foundation's built-in folding options for maximum compatibility.
// - NFKC applied first to decompose compatibility characters (e.g., ﬁ → fi).
// - Diacritic folding via String.folding(options:) for locale-independent behavior.
// - Full-width → half-width handled by NFKC (Unicode compatibility decomposition).
// - CJK characters are space-separated so FTS5 unicode61 tokenizes them individually.
//   Without this, Chinese/Japanese/Korean text forms one giant token and substring
//   search fails.
// - Stateless enum — all methods are static.
//
// @coordinates-with SearchIndexStore.swift, SearchTokenizer.swift

import Foundation

/// Normalizes text for search indexing and query matching.
enum SearchTextNormalizer {
    /// Independent of TXT decoding: all persisted formats must refresh tokens.
    /// 3: EPUB text lost its hidden titles and undecoded entities, so stored books are read again.
    /// 4: Hebrew PDF pages hold logical brackets, so stored page text and its digest changed.
    /// 5: Preserve comparisons and ambiguous brackets that version 4 could reverse.
    static let indexVersion = "compatibility-spans-5"

    /// Applies all normalization steps to the input text.
    ///
    /// Steps (in order):
    /// 1. Unicode NFKC (compatibility decomposition + canonical composition)
    /// 2. Case folding (lowercase)
    /// 3. Diacritic folding (remove combining marks)
    ///
    /// NFKC handles full-width → half-width conversion as part of compatibility decomposition.
    static func normalize(_ text: String) -> String {
        guard !text.isEmpty else { return "" }

        // Step 1: NFKC normalization — decomposes compatibility chars (ﬁ→fi, ０→0, Ａ→A)
        let nfkc = text.precomposedStringWithCompatibilityMapping

        // Step 2+3: Case folding + diacritic folding in one pass
        // .caseInsensitive = lowercase, .diacriticInsensitive = strip combining marks
        let folded = nfkc.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: nil  // nil = locale-independent
        )

        // Foundation deliberately retains Hebrew vowel/cantillation marks even
        // with .diacriticInsensitive. Remove those marks only from search keys;
        // original text and UTF-16 token spans remain unchanged.
        return String(String.UnicodeScalarView(folded.unicodeScalars.filter {
            !(0x0590...0x05FF).contains($0.value)
                || $0.properties.generalCategory != .nonspacingMark
        }))
    }

    /// Inserts spaces between CJK characters so FTS5 unicode61 tokenizes each
    /// ideograph individually. Without this, a run like "关于编程" is a single
    /// token and searching for "编程" returns no results.
    ///
    /// CJK ranges covered:
    /// - CJK Unified Ideographs (U+4E00–U+9FFF)
    /// - CJK Extension A (U+3400–U+4DBF)
    /// - CJK Extension B+ (U+20000–U+2FA1F)
    /// - CJK Compatibility Ideographs (U+F900–U+FAFF)
    /// - Hangul Syllables (U+AC00–U+D7AF)
    /// - Katakana (U+30A0–U+30FF), Hiragana (U+3040–U+309F)
    static func segmentCJK(_ text: String) -> String {
        guard !text.isEmpty else { return "" }

        var result = String()
        result.reserveCapacity(text.count * 2)
        var prevWasCJK = false

        for char in text {
            let isCJK = Self.isCJKCharacter(char)
            if isCJK && !result.isEmpty && !prevWasCJK {
                // Non-CJK → CJK boundary: insert space if last char isn't already space
                if result.last != " " {
                    result.append(" ")
                }
            } else if !isCJK && prevWasCJK && char != " " {
                // CJK → non-CJK boundary
                result.append(" ")
            } else if isCJK && prevWasCJK {
                // CJK → CJK: separate each character
                result.append(" ")
            }
            result.append(char)
            prevWasCJK = isCJK
        }
        return result
    }

    /// Checks if a character is a CJK ideograph, kana, or Hangul syllable/jamo.
    static func isCJKCharacter(_ char: Character) -> Bool {
        guard let scalar = char.unicodeScalars.first else { return false }
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v)      // CJK Unified Ideographs
            || (0x3400...0x4DBF).contains(v)       // CJK Extension A
            || (0x20000...0x2FA1F).contains(v)     // CJK Extension B+
            || (0xF900...0xFAFF).contains(v)       // CJK Compatibility
            || (0xAC00...0xD7AF).contains(v)       // Hangul Syllables
            || (0x1100...0x11FF).contains(v)       // Hangul Jamo
            || (0x3130...0x318F).contains(v)       // Hangul Compatibility Jamo
            || (0x30A0...0x30FF).contains(v)       // Katakana
            || (0xFF65...0xFF9F).contains(v)       // Halfwidth Katakana
            || (0x3040...0x309F).contains(v)       // Hiragana
    }
}


/// The indexed search remains word-oriented. In-book PDF Find additionally
/// supports literal and mark-insensitive substrings, both in raw UTF-16 space.
enum ReadrPDFSearchMode: String, CaseIterable, Sendable {
    case literal, normalized, hebrewSpacing, indexed

    var title: String {
        switch self {
        case .literal: String(localized: "Find text")
        case .normalized: String(localized: "Ignore diacritics")
        case .hebrewSpacing: String(localized: "Hebrew PDF spacing (possible matches)")
        case .indexed: String(localized: "Indexed words")
        }
    }
}

/// Pure page-text matching. The normalization map never changes the original
/// source string or its persisted locators. A match is always an original range.
enum ReadrPDFSearchRanges {
    /// Split before tokenization and matching. Filtering afterward can hide a
    /// valid match overlapping a rejected one at the start of the next column.
    static func sections(in text: String, sectionBreaks: [Int]) -> [(start: Int, text: String)] {
        guard !sectionBreaks.isEmpty else { return [(0, text)] }
        let source = text as NSString
        var start = 0
        var parts: [(Int, String)] = []
        for boundary in sectionBreaks where boundary > start && boundary < source.length {
            parts.append((start, source.substring(with: NSRange(location: start, length: boundary - start))))
            start = boundary
        }
        parts.append((start, source.substring(from: start)))
        return parts
    }

    static func isWithinSection(_ text: String, start: Int, end: Int, sectionBreaks: [Int] = []) -> Bool {
        let source = text as NSString
        guard start >= 0, start < end, end <= source.length,
              !sectionBreaks.contains(where: { start < $0 && $0 < end }) else { return false }
        return source.range(of: "\u{2029}", options: .literal,
            range: NSRange(location: start, length: end - start)).location == NSNotFound
    }

    static func ranges(of query: String, in text: String, normalized: Bool,
                       recoverHebrewSpacing: Bool = false, sectionBreaks: [Int] = []) -> [NSRange] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, !text.isEmpty, !needle.contains("\u{2029}") else { return [] }
        if !sectionBreaks.isEmpty {
            return sections(in: text, sectionBreaks: sectionBreaks).flatMap { part in
                ranges(of: needle, in: part.text, normalized: normalized, recoverHebrewSpacing: recoverHebrewSpacing)
                    .map { NSRange(location: part.start + $0.location, length: $0.length) }
            }
        }
        if !normalized {
            return occurrences(of: needle, in: text as NSString, options: [.caseInsensitive])
        }
        let key = SearchTextNormalizer.normalize(needle)
        guard !key.isEmpty else { return [] }

        // Foundation's compatibility folding may expand a grapheme (ﬁ → fi)
        // or remove Hebrew marks. Map every resulting UTF-16 unit back to the
        // complete source grapheme; never synthesize offsets in normalized text.
        var folded = ""
        var origins: [NSRange] = []
        var offset = 0
        let characters = Array(text)
        // PDFKit may insert a space between adjacent pointed glyphs (e.g.
        // "הַ יּוֹצֵא"). The exact/normalized modes never join word boundaries.
        // This explicitly opt-in recovery treats a single ASCII space between
        // two marked Hebrew graphemes as a possible layout artifact, and only
        // for one Hebrew word. A recovered range is labelled as approximate.
        let allowRecovery = recoverHebrewSpacing && key.unicodeScalars.count >= 2
            && key.unicodeScalars.count <= 64
            && key.unicodeScalars.allSatisfy { (0x05D0...0x05EA).contains($0.value) }
        for (index, character) in characters.enumerated() {
            let source = String(character)
            let rawRange = NSRange(location: offset, length: source.utf16.count)
            offset += rawRange.length
            if allowRecovery, character == " ", index > 0, index + 1 < characters.count,
               isPointedHebrew(characters[index - 1]), isPointedHebrew(characters[index + 1]) {
                continue
            }
            let part = SearchTextNormalizer.normalize(source)
            folded.append(part)
            origins.append(contentsOf: repeatElement(rawRange, count: part.utf16.count))
        }
        var seen = Set<NSRange>()
        return occurrences(of: key, in: folded as NSString, options: [.literal]).compactMap { hit in
            guard hit.length > 0, hit.location >= 0, NSMaxRange(hit) <= origins.count else { return nil }
            let first = origins[hit.location]
            let last = origins[NSMaxRange(hit) - 1]
            let raw = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
            return seen.insert(raw).inserted ? raw : nil
        }
    }

    /// Both adjacent graphemes must contain a Hebrew base and a mark.
    /// Compatibility decomposition includes presentation-form glyphs.
    private static func isPointedHebrew(_ character: Character) -> Bool {
        let scalars = String(character).decomposedStringWithCompatibilityMapping.unicodeScalars
        return scalars.contains { (0x05D0...0x05EA).contains($0.value) }
            && scalars.contains {
                (0x0590...0x05FF).contains($0.value)
                    && $0.properties.generalCategory == .nonspacingMark
            }
    }

    private static func occurrences(of needle: String, in source: NSString,
                                    options: NSString.CompareOptions) -> [NSRange] {
        guard !needle.isEmpty else { return [] }
        var results: [NSRange] = []
        var offset = 0
        while offset < source.length {
            let hit = source.range(of: needle, options: options,
                                   range: NSRange(location: offset, length: source.length - offset))
            guard hit.location != NSNotFound, hit.length > 0 else { break }
            results.append(hit)
            offset = NSMaxRange(hit)
        }
        return results
    }

    static func contextWindow(in source: NSString, match: NSRange, before: Int, after: Int,
                              sectionBreaks: [Int] = []) -> NSRange {
        var start = max(0, match.location - before)
        var end = NSMaxRange(match) + min(after, source.length - NSMaxRange(match))
        for boundary in sectionBreaks {
            if boundary <= match.location { start = max(start, boundary) }
            if boundary >= NSMaxRange(match) { end = min(end, boundary) }
        }
        let left = source.range(of: "\u{2029}", options: .backwards,
            range: NSRange(location: start, length: match.location - start))
        let right = source.range(of: "\u{2029}", options: [],
            range: NSRange(location: NSMaxRange(match), length: end - NSMaxRange(match)))
        if left.location != NSNotFound { start = NSMaxRange(left) }
        if right.location != NSNotFound { end = right.location }
        return NSRange(location: start, length: end - start)
    }

    /// Compact, grapheme-safe context with Readr's existing 24/32-character budget.
    /// Omit incomplete context-edge tokens, but never trim the original match.
    /// A match inside an unbroken long token keeps the bounded fragment.
    static func snippet(in text: String, range: NSRange, sectionBreaks: [Int] = []) -> String {
        let source = text as NSString
        guard range.location >= 0, range.location < source.length,
              range.length > 0, range.length <= source.length - range.location,
              isWithinSection(text, start: range.location, end: NSMaxRange(range),
                              sectionBreaks: sectionBreaks) else { return "" }
        let bounded = contextWindow(in: source, match: range, before: 24, after: 32, sectionBreaks: sectionBreaks)
        let window = source.rangeOfComposedCharacterSequences(for: bounded)
        guard let context = Range(window, in: text),
              let match = Range(source.rangeOfComposedCharacterSequences(for: range), in: text) else { return "" }
        var lower = context.lowerBound
        var upper = context.upperBound
        if lower > text.startIndex, !sectionBreaks.contains(window.location),
           !text[text.index(before: lower)].isWhitespace, !text[lower].isWhitespace,
           let boundary = text[lower..<match.lowerBound].firstIndex(where: \.isWhitespace) {
            lower = text.index(after: boundary)
        }
        if upper < text.endIndex, !sectionBreaks.contains(NSMaxRange(window)),
           !text[text.index(before: upper)].isWhitespace, !text[upper].isWhitespace,
           let boundary = text[match.upperBound..<upper].lastIndex(where: \.isWhitespace) {
            upper = boundary
        }
        return text[lower..<upper].split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
