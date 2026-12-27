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

extension ReadrPDFPageText {
    /// Legacy locators refer to native text, even when the same words have
    /// become a different, unique phrase elsewhere in the repaired text.
    func legacyRanges(of quote: String, before: String? = nil, after: String? = nil) -> [NSRange] {
        guard let native = ReadrPDFQuoteResolver.uniqueRange(of: quote, in: source, before: before, after: after)
        else { return [] }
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
              candidate.text.utf16.elementsEqual(quote.utf16),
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
        return ink.utf16.elementsEqual(span.text.filter { !$0.isWhitespace }.utf16)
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
