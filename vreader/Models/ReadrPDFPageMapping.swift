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

    /// Correct a page only when most of its brackets beside Hebrew or numbers
    /// face the wrong way. A bracket whose own spacing is right never changes.
    static func restored(in text: String) -> String {
        guard text.unicodeScalars.contains(where: { mirrored[$0] != nil }) else { return text }
        var units = Array(text.unicodeScalars)
        var agree = 0, contradict = 0
        var candidates = [Int]()
        for index in units.indices where mirrored[units[index]] != nil {
            let opens = "([{<".unicodeScalars.contains(units[index])
            guard let side = opening(at: index, in: units) else {
                candidates.append(index)
                continue
            }
            let inner = side ? units[index + 1] : units[index - 1]
            if side != opens { candidates.append(index) }
            guard !isLatin(inner) else { continue }
            if side == opens { agree += 1 } else { contradict += 1 }
        }
        guard contradict > agree else { return text }
        let original = units
        for index in candidates where !insideLatin(index, in: original) {
            units[index] = mirrored[units[index]] ?? units[index]
        }
        var result = String.UnicodeScalarView()
        result.append(contentsOf: units)
        return String(result)
    }

    static func swapped(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        result.append(contentsOf: text.unicodeScalars.map { mirrored[$0] ?? $0 })
        return String(result)
    }

    /// For text whose position is verified separately. Quotes saved before
    /// this correction may still hold the printed shapes.
    static func sameLiteral(_ a: String, _ b: String) -> Bool {
        func neutral(_ text: String) -> [Unicode.Scalar] {
            text.unicodeScalars.map { scalar in
                mirrored[scalar].map { min(scalar, $0) } ?? scalar
            }
        }
        return a.utf16.elementsEqual(b.utf16) || neutral(a) == neutral(b)
    }

    private static func opening(at index: Int, in units: [Unicode.Scalar]) -> Bool? {
        func space(_ i: Int) -> Bool { !units.indices.contains(i) || units[i].properties.isWhitespace }
        func ink(_ i: Int) -> Bool { !space(i) && mirrored[units[i]] == nil }
        if space(index - 1), ink(index + 1) { return true }
        guard ink(index - 1) else { return nil }
        return space(index + 1) || ".,:;!?".unicodeScalars.contains(units[index + 1]) ? false : nil
    }

    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isAlphabetic && !ReadrPDFPageText.needsOrdering(String(scalar))
    }

    private static func insideLatin(_ index: Int, in units: [Unicode.Scalar]) -> Bool {
        guard let before = units[..<index].last(where: { $0.properties.isAlphabetic }),
              let after = units[(index + 1)...].first(where: { $0.properties.isAlphabetic }) else { return false }
        return isLatin(before) && isLatin(after)
    }
}

extension ReadrPDFPageText {
    /// Legacy locators refer to native text, even when the same words have
    /// become a different, unique phrase elsewhere in the repaired text.
    func legacyRanges(of quote: String, before: String? = nil, after: String? = nil) -> [NSRange] {
        if let native = ReadrPDFQuoteResolver.uniqueRange(of: quote, in: source, before: before, after: after) {
            return savedRanges(forNative: native)
        }
        // Newer quotes hold logical brackets, the native text printed ones.
        let printed = ReadrPDFBrackets.swapped(quote)
        guard !printed.utf16.elementsEqual(quote.utf16), let native = ReadrPDFQuoteResolver.uniqueRange(
            of: printed, in: source, before: before.map(ReadrPDFBrackets.swapped),
            after: after.map(ReadrPDFBrackets.swapped)) else { return [] }
        return savedRanges(forNative: native)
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
        guard mapped.count > 1 else { return mapped }
        // Keep the original start as the navigation anchor across reordered runs.
        let start = ranges(forNative: NSRange(location: native.location, length: 1)).first
        guard let start, let index = mapped.firstIndex(where: { NSLocationInRange(start.location, $0) }) else {
            return mapped
        }
        return [mapped[index]] + mapped.enumerated().compactMap { $0.offset == index ? nil : $0.element }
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
