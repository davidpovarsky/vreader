import Foundation

/// Legacy page/quote locators have no occurrence range. Resolve only one exact
/// literal match on that page, optionally disambiguated by its original context.
/// Ambiguous/missing quotes deliberately remain page-level navigation.
enum ReadrPDFQuoteResolver {
    static func uniqueRange(of quote: String, in text: String,
                            before: String? = nil, after: String? = nil) -> NSRange? {
        guard !quote.isEmpty else { return nil }
        let source = text as NSString
        var start = 0
        var only: NSRange?
        while start < source.length {
            let range = source.range(of: quote, options: .literal,
                range: NSRange(location: start, length: source.length - start))
            guard range.location != NSNotFound, range.length > 0 else { break }
            // NSString searches raw UTF-16 ranges. Advance one code unit after
            // the match start so overlapping literals are not skipped; the
            // context after the quote still starts at its actual end.
            start = range.location + 1
            let beforeStart = range.location - (before?.utf16.count ?? 0)
            if matchesContext(before, startingAt: beforeStart, in: source),
               matchesContext(after, startingAt: NSMaxRange(range), in: source) {
                if only != nil { return nil }
                only = range
            }
        }
        return only
    }

    private static func matchesContext(_ context: String?, startingAt start: Int, in source: NSString) -> Bool {
        guard let context, !context.isEmpty else { return true }
        let units = context.utf16
        guard start >= 0, start <= source.length, units.count <= source.length - start else { return false }
        // Compare original code units, without turning a context boundary
        // inside a surrogate pair into a replacement character.
        return units.enumerated().allSatisfy { offset, unit in
            source.character(at: start + offset) == unit
        }
    }
}

/// PDFKit on iOS returns the printed shape of a bracket in a right-to-left
/// run, so "(א)" arrives as ")א(". Spacing shows which side a bracket is on.
/// Every replacement keeps its UTF-16 length, so no offset moves.
enum ReadrPDFBrackets {
    private static let mirrored: [Unicode.Scalar: Unicode.Scalar] = [
        "(": ")", ")": "(", "[": "]", "]": "[", "{": "}", "}": "{", "<": ">", ">": "<"
    ]
    private static let reach = 400

    // Native streams can join different physical rows with a single space.
    // Conversely, literal line breaks must hold even without usable geometry.
    static func restored(in text: String, entries: [ReadrPDFPageText.Entry] = []) -> String {
        guard hasBracket(text) else { return text }
        let breaks = Set(zip(entries, entries.dropFirst()).compactMap { a, b in
            a.line != b.line || a.column != b.column ? b.logical.location : nil
        })
        let units = Array(text.unicodeScalars)
        var start = 0
        var offset = 0
        var lines: [(range: Range<Int>, marks: [Int], balance: Int)] = []
        func record(until end: Int) {
            let marks = (start..<end).filter { mirrored[units[$0]] != nil }
            guard !marks.isEmpty else { return }
            let balance = marks.reduce(0) { count, i in
                if "([{".unicodeScalars.contains(units[i]) { return count + 1 }
                if ")]}".unicodeScalars.contains(units[i]) { return count - 1 }
                return count
            }
            lines.append((start..<end, marks, balance))
        }
        for i in units.indices {
            let newline = CharacterSet.newlines.contains(units[i])
            if newline || breaks.contains(offset) {
                record(until: i)
                start = newline ? i + 1 : i
            }
            offset += units[i].utf16.count
        }
        record(until: units.endIndex)

        // An open group can veto a repair across a wrap. A self-contained
        // outward pair has zero balance even if its content was uncertain.
        let lastClose = lines.lastIndex { $0.balance < 0 } ?? -1
        var result = units
        var openings = [Unicode.Scalar]()
        var wrapStart: Int?
        for (i, row) in lines.enumerated() {
            let line = units[row.range]
            if openings.isEmpty, row.balance == 0 || i > lastClose,
               let changes = corrections(in: line, marks: row.marks) {
                for index in changes { result[index] = mirrored[units[index]] ?? units[index] }
                if !changes.isEmpty || i > lastClose { continue }
            }
            // Leave a two-line printed citation untouched. Its trailing '('
            // cannot enclose later rows if there is no unmatched close ahead.
            let mark = row.marks[0]
            if let end = wrapStart, i == lastClose + 1, row.marks.count == 1, units[mark] == "(",
               (1...2).contains(line.startIndex - end),
               units[end..<line.startIndex].allSatisfy(CharacterSet.newlines.contains),
               mark + 1 == line.endIndex || units[mark + 1].properties.isWhitespace,
               mark > line.startIndex, line[..<mark].allSatisfy(isHebrewLetter) {
                continue
            }
            if openings.isEmpty, i == lastClose, row.marks.count == 1, units[mark] == ")",
               mark == line.startIndex || units[mark - 1].properties.isWhitespace,
               mark + 1 < line.endIndex, line[(mark + 1)...].allSatisfy(isHebrewLetter) {
                wrapStart = line.endIndex
            }
            // An unmatched list closer cannot cancel a later opening. Preserve
            // the order and kind of groups that may continue onto another row.
            for index in row.marks {
                let mark = units[index]
                if "([{".unicodeScalars.contains(mark) {
                    openings.append(mark)
                } else if openings.last == mirrored[mark] {
                    openings.removeLast()
                }
            }
        }
        return string(result)
    }

    static func hasBracket(_ text: String) -> Bool { text.unicodeScalars.contains { mirrored[$0] != nil } }

    /// The same text with every bracket reduced to one shape per kind. Quotes
    /// saved before this correction may still hold the printed shapes.
    static func neutral(_ text: String) -> String {
        string(text.unicodeScalars.map { scalar in mirrored[scalar].map { min(scalar, $0) } ?? scalar })
    }

    /// For text whose position is verified separately.
    static func sameLiteral(_ a: String, _ b: String) -> Bool {
        neutral(a).utf16.elementsEqual(neutral(b).utf16)
    }

    private typealias Line = ArraySlice<Unicode.Scalar>

    // Only flat, complete pairs are evidence. An intervening bracket (even
    // in f(x)) or an unmatched endpoint makes the entire line uncertain.
    private static func corrections(in line: Line, marks: [Int]) -> [Int]? {
        guard marks.count.isMultiple(of: 2) else { return nil }
        var changes = [Int]()
        var hasHebrewPair = false
        for i in stride(from: 0, to: marks.count, by: 2) {
            let a = marks[i], b = marks[i + 1]
            // Two consecutive Hebrew labels directly introducing a citation
            // have their own order. A lone list marker supplies no evidence.
            if i == 0, marks.count >= 4, line[a] == "(", line[b] == "(",
               a == line.startIndex + 1, b == a + 3, marks[2] == b + 2,
               line[a + 1].properties.isWhitespace, line[b + 1].properties.isWhitespace,
               isHebrewLetter(line[a - 1]), isHebrewLetter(line[b - 1]),
               line[b - 1].value == line[a - 1].value + 1 {
                changes += [a, b]
                continue
            }
            guard mirrored[line[a]] == line[b] else { return nil }
            guard ")]}".unicodeScalars.contains(line[a]) else { continue }
            guard b - a <= reach, b > a + 1,
                  a == line.startIndex || line[a - 1].properties.isWhitespace else { return nil }
            let content = line[(a + 1)..<b]
            let separated = b + 1 == line.endIndex || line[b + 1].properties.isWhitespace
                || ".,:;!?".unicodeScalars.contains(line[b + 1])
            guard !line[a + 1].properties.isWhitespace, !line[b - 1].properties.isWhitespace,
                  separated || isHebrewLetter(line[b + 1]) else { return nil }
            if isCitation(content, bracket: line[a]) {
                hasHebrewPair = true
            } else {
                // A bounded but uncertain pair cannot invalidate its neighbours.
                guard separated else { return nil }
                guard a >= line.startIndex + 2, b + 2 < line.endIndex,
                      isHebrewLetter(line[a - 2]), line[b + 1].properties.isWhitespace,
                      isHebrewLetter(line[b + 2]), isName(content) else { continue }
            }
            changes += [a, b]
        }
        return hasHebrewPair ? changes : []
    }

    private static func isCitation(_ content: Line, bracket: Unicode.Scalar) -> Bool {
        guard let first = content.first, isHebrewLetter(first),
              !(bracket == "]" && content.contains { $0 == "," || $0 == ";" }) else { return false }
        var letters = 0, digits = 0
        let decimal: ClosedRange<UInt32> = 0x30...0x39
        for i in content.indices {
            let scalar = content[i]
            if isHebrewLetter(scalar) { letters += 1; continue }
            if decimal.contains(scalar.value) {
                // A single variable or a long/grouped number is ambiguous.
                let prior = content[i - 1]
                guard bracket == ")", letters >= 2, digits < 4,
                      digits == 0 ? prior.properties.isWhitespace : decimal.contains(prior.value) else { return false }
                digits += 1
                continue
            }
            guard (0x0591...0x05C7).contains(scalar.value) || scalar.properties.isWhitespace
                || "״׳־.,:;!?'\"".unicodeScalars.contains(scalar) else { return false }
        }
        return true
    }

    private static func isHebrewLetter(_ scalar: Unicode.Scalar) -> Bool {
        (0x05D0...0x05EA).contains(scalar.value)
    }

    private static func isName(_ content: Line) -> Bool {
        let words = content.split(separator: " ", omittingEmptySubsequences: false)
        return words.count >= 2 && words.allSatisfy { word in
            word.count > 1 && word.first?.properties.isUppercase == true
                && word.dropFirst().allSatisfy { $0.properties.isLowercase }
        }
    }

    private static func string(_ units: [Unicode.Scalar]) -> String {
        String(String.UnicodeScalarView(units))
    }
}

extension ReadrPDFPageText {
    /// Use the page's bracket decisions even if only one endpoint is selected.
    func correctedText(forNative ranges: [NSRange]) -> String? {
        var selection: NSRange?
        let length = source.utf16.count
        for part in ranges where part.length != 0 {
            guard part.location >= 0, part.location < length, part.length > 0,
                  part.length <= length - part.location else { return nil }
            if let previous = selection {
                // PDFKit may split a run, but a gap has no verified separator.
                guard NSMaxRange(previous) == part.location else { return nil }
                selection = NSUnionRange(previous, part)
            } else {
                selection = part
            }
        }
        guard let native = selection else { return nil }
        let mapped = savedRanges(forNative: native)
        guard mapped.count == 1, let logical = mapped.first, logical.length == native.length,
              !sectionBreaks.contains(where: { logical.location < $0 && $0 < NSMaxRange(logical) }),
              let original = Range(native, in: source), let corrected = Range(logical, in: text) else { return nil }
        let result = String(text[corrected])
        return ReadrPDFBrackets.sameLiteral(String(source[original]), result) ? result : nil
    }

    /// Legacy locators refer to native text, even when the same words have
    /// become a different, unique phrase elsewhere in the repaired text.
    func legacyRanges(of quote: String, before: String? = nil, after: String? = nil) -> [NSRange] {
        let containsBrackets = [quote, before, after].compactMap { $0 }.contains(where: ReadrPDFBrackets.hasBracket)
        func literal(_ value: String) -> String {
            containsBrackets ? ReadrPDFBrackets.neutral(value) : value
        }
        // A unique exact spelling today may have denoted a different occurrence
        // under an earlier repair. Require uniqueness across all spellings.
        func unique(in page: String) -> NSRange? {
            ReadrPDFQuoteResolver.uniqueRange(of: literal(quote), in: literal(page),
                before: before.map(literal), after: after.map(literal))
        }
        guard let native = unique(in: source) else { return [] }
        let mapped = savedRanges(forNative: native)
        if containsBrackets, needsRangeMapping {
            // A reordered page may spell the same phrase on a different row.
            guard let logical = unique(in: text), mapped == [logical] else { return [] }
        }
        return mapped
    }

    func savedRanges(forNativeRanges ranges: [NSRange]) -> [NSRange] {
        var result: [NSRange] = []
        for range in ranges {
            let mapped = savedRanges(forNative: range)
            guard !mapped.isEmpty else { return [] }
            result += mapped
        }
        return result
    }

    func savedRanges(forNative native: NSRange) -> [NSRange] {
        let mapped = ranges(forNative: native)
        guard let ink = mapped.first else { return [] }
        if mapped.count == 1 { return [includingSelectedWhitespace(ink, native: native)] }
        // Keep the original start as the navigation anchor across reordered runs.
        let start = ranges(forNative: NSRange(location: native.location, length: 1)).first
        guard let start, let index = mapped.firstIndex(where: { NSLocationInRange(start.location, $0) }) else {
            return mapped
        }
        return [mapped[index]] + mapped.enumerated().compactMap { $0.offset == index ? nil : $0.element }
    }

    // A mapped run can omit selected spaces outside its first and last boxes.
    // Restore only the selected part of a gap proven by both adjacent glyphs.
    private func includingSelectedWhitespace(_ ink: NSRange, native: NSRange) -> NSRange {
        guard ink.length < native.length,
              let first = entries.firstIndex(where: { $0.logical.location == ink.location }),
              let last = entries.lastIndex(where: { NSMaxRange($0.logical) == NSMaxRange(ink) }) else { return ink }
        let left = entries[first].glyph.range.location - native.location
        let right = NSMaxRange(native) - NSMaxRange(entries[last].glyph.range)
        guard left >= 0, right >= 0, left + ink.length + right == native.length else { return ink }

        func verifiedGap(before index: Int, covering count: Int) -> Bool {
            guard count > 0 else { return true }
            guard index > 0, index < entries.count else { return false }
            let a = entries[index - 1], b = entries[index]
            let start = NSMaxRange(a.glyph.range), mappedStart = NSMaxRange(a.logical)
            let length = b.glyph.range.location - start
            guard a.line == b.line, a.column == b.column, length >= count,
                  b.logical.location - mappedStart == length else { return false }
            let gap = (source as NSString).substring(with: NSRange(location: start, length: length))
            let mapped = (text as NSString).substring(with: NSRange(location: mappedStart, length: length))
            return gap.allSatisfy(\.isWhitespace) && gap.utf16.elementsEqual(mapped.utf16)
        }
        guard verifiedGap(before: first, covering: left),
              verifiedGap(before: last + 1, covering: right) else { return ink }
        return NSRange(location: ink.location - left, length: native.length)
    }

    func legacyRange(of quote: String, before: String? = nil, after: String? = nil) -> NSRange? {
        legacyRanges(of: quote, before: before, after: after).first
    }

    /// Geometry cannot encode leading/trailing whitespace. Recover the edges
    /// from the saved literal only when the full quote covers the same ink.
    func span(rectangles: [CGRect], quote: String) -> ReadrPDFTextSpan? {
        guard let ink = span(rectangles: rectangles) else { return nil }
        let left = quote.prefix(while: { $0.isWhitespace }).utf16.count
        guard ink.range.location >= left,
              let candidate = selectionSpan(for: NSRange(location: ink.range.location - left, length: quote.utf16.count)),
              ReadrPDFBrackets.sameLiteral(candidate.text, quote),
              candidate.matches(rectangles: rectangles) else { return nil }
        return candidate
    }

    /// An unreadable interior glyph may be covered by a larger native run.
    /// Only pass complete runs to PDFKit for independent string and box checks.
    func canVerifyDrag(_ span: ReadrPDFTextSpan) -> Bool {
        let original = source as NSString
        var ink = ""
        for fragment in span.fragments {
            let r = fragment.range
            guard r.location >= 0, r.location < original.length,
                  r.length > 0, r.length <= original.length - r.location else { return false }
            ink += original.substring(with: r).filter { !$0.isWhitespace }
        }
        return ReadrPDFBrackets.sameLiteral(ink, span.text.filter { !$0.isWhitespace })
    }

    func stationaryEndpoint(nativeRanges: [NSRange], near point: CGPoint, tolerance: CGFloat) -> CGPoint? {
        let ranges = savedRanges(forNativeRanges: nativeRanges)
        guard let lower = ranges.map(\.location).min(), let upper = ranges.map({ NSMaxRange($0) }).max(),
              let span = span(for: NSRange(location: lower, length: upper - lower)),
              let a = span.fragments.first, let b = span.fragments.last else { return nil }
        func center(_ nativeOffset: Int) -> CGPoint? {
            guard let pos = self.ranges(forNative: NSRange(location: nativeOffset, length: 1)).first,
                  let rect = bounds(at: pos.location) else { return nil }
            return CGPoint(x: rect.midX, y: rect.midY)
        }
        guard let first = center(a.range.location), let last = center(NSMaxRange(b.range) - 1) else { return nil }
        let d1 = hypot(point.x - first.x, point.y - first.y)
        let d2 = hypot(point.x - last.x, point.y - last.y)
        guard min(d1, d2) <= tolerance else { return nil }
        return d1 < d2 ? last : first
    }
}
