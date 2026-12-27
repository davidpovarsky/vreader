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
              let candidate = span(for: NSRange(location: ink.range.location - left, length: quote.utf16.count)),
              candidate.text.utf16.elementsEqual(quote.utf16),
              candidate.matches(rectangles: rectangles) else { return nil }
        return candidate
    }

    func stationaryEndpoint(nativeRanges: [NSRange], near point: CGPoint, tolerance: CGFloat) -> CGPoint? {
        let ranges = nativeRanges.flatMap { self.ranges(forNative: $0) }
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

extension ReadrPDFPageText {
    /// Keep an unreadable native line verbatim. Its neighbours can still be
    /// ordered independently, without fabricating a box for the missing glyph.
    static func repairRegions(source: String, glyphs: [ReadrPDFGlyph], missing: [NSRange])
        -> (text: String, entries: [Entry], missing: [NSRange]) {
        let ns = source as NSString
        var result = ""
        var entries = [Entry]()
        var holes = [NSRange]()
        var start = 0, cursor = 0, offset = 0, section = 0, line = 0

        func append(until end: Int, damaged: Bool) {
            guard end > start else { return }
            let range = NSRange(location: start, length: end - start)
            let portion = ns.substring(with: range)
            let first = cursor
            while cursor < glyphs.count && glyphs[cursor].range.location < end { cursor += 1 }
            let slice = glyphs[first..<cursor]
            if damaged {
                for glyph in slice {
                    let logical = NSRange(location: offset + glyph.range.location - start, length: glyph.range.length)
                    entries.append(.init(glyph: glyph, logical: logical, line: line, column: section))
                }
                result += portion
                offset += range.length
                section += 1
                line += 1
            } else {
                let local = slice.map {
                    ReadrPDFGlyph(text: $0.text, range: NSRange(location: $0.range.location - start,
                        length: $0.range.length), bounds: $0.bounds)
                }
                let region = ReadrPDFPageText(source: portion, glyphs: local)
                for item in region.entries {
                    let native = NSRange(location: start + item.glyph.range.location, length: item.glyph.range.length)
                    let logical = NSRange(location: offset + item.logical.location, length: item.logical.length)
                    entries.append(.init(glyph: .init(text: item.glyph.text, range: native, bounds: item.glyph.bounds),
                        logical: logical, line: line + item.line, column: section + item.column))
                }
                result += region.text
                offset += region.text.utf16.count
                if region.isRepaired, let last = portion.last, last.isWhitespace {
                    result.append(last)
                    offset += last.utf16.count
                }
                section += (region.entries.map(\.column).max() ?? 0) + 1
                line += (region.entries.map(\.line).max() ?? 0) + 1
            }
            start = end
        }

        // Some producers separate even physical rows with spaces. A
        // baseline change between visible runs also bounds the damaged area.
        var breaks = [Int]()
        for (a, b) in zip(glyphs, glyphs.dropFirst()) {
            let dy = abs(a.bounds.midY - b.bounds.midY)
            if dy > max(a.bounds.height, b.bounds.height) * 0.65 {
                let end = NSMaxRange(a.range)
                let gap = ns.substring(with: NSRange(location: end, length: b.range.location - end))
                if gap.allSatisfy(\.isWhitespace) { breaks.append(b.range.location) }
            }
        }
        var delta = 0, boundary = 0
        for hole in missing {
            if hole.location >= start {
                let damaged = ns.lineRange(for: hole)
                while boundary < breaks.count && breaks[boundary] <= hole.location { boundary += 1 }
                let lower = boundary > 0 ? breaks[boundary - 1] : 0
                let upper = boundary < breaks.count ? breaks[boundary] : ns.length
                append(until: max(lower, damaged.location), damaged: false)
                delta = offset - start
                append(until: min(upper, NSMaxRange(damaged)), damaged: true)
            }
            holes.append(NSRange(location: hole.location + delta, length: hole.length))
        }
        append(until: ns.length, damaged: false)
        return (result, entries, holes)
    }
}
