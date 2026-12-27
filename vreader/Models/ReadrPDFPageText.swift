import Foundation

struct ReadrPDFGlyph: Sendable, Equatable {
    let text: String
    let range: NSRange
    let bounds: CGRect
}

struct ReadrPDFOrderedLine: Sendable {
    let column: Int
    let words: [[ReadrPDFGlyph]]
}

struct ReadrPDFTextSpan: Sendable {
    struct Fragment: Sendable {
        var range: NSRange
        var bounds: CGRect
    }

    let text: String
    let range: NSRange
    let fragments: [Fragment]
    let rectangles: [CGRect]

    static func samePosition(_ a: CGRect, _ b: CGRect) -> Bool {
        guard !a.isEmpty, !b.isEmpty, !a.isInfinite, !b.isInfinite else { return false }
        // PDFKit rounds run and glyph edges separately. Never accept an
        // adjacent character, a different line, or a whole-column union.
        let tolerance = min(1.5, min(a.height, a.width) * 0.25)
        return abs(a.minX - b.minX) <= tolerance && abs(a.maxX - b.maxX) <= tolerance
            && abs(a.minY - b.minY) <= tolerance && abs(a.maxY - b.maxY) <= tolerance
    }

    func matches(rectangles actual: [CGRect]) -> Bool {
        rectangles.count == actual.count && zip(rectangles, actual).allSatisfy(Self.samePosition)
    }
}

/// Both offsets are page-local UTF-16. A space inserted at a geometric gap
/// has no native character. A span across it keeps separate source fragments.
struct ReadrPDFPageText: Sendable {
    struct Entry: Sendable {
        let glyph: ReadrPDFGlyph
        let logical: NSRange
        let line: Int
        let column: Int
    }

    let source: String
    let text: String
    let entries: [Entry]
    var isRepaired: Bool { !source.utf16.elementsEqual(text.utf16) }
    private let missing: [NSRange]
    var estimatedBytes: Int {
        512 + 2 * (source.utf8.count + text.utf8.count)
            + entries.count * (MemoryLayout<Entry>.stride + 64) + missing.count * 32
    }

    static func needsOrdering(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter { $0.properties.isAlphabetic }
        let hebrew = letters.filter { (0x0590...0x05FF).contains($0.value) || (0xFB1D...0xFB4F).contains($0.value) }
        return !hebrew.isEmpty && hebrew.count * 2 >= letters.count
    }

    init(source: String, glyphs: [ReadrPDFGlyph]) {
        self.source = source
        let (glyphs, missing) = Self.validated(glyphs, in: source)
        if !missing.isEmpty, !glyphs.isEmpty, Self.needsOrdering(source) {
            let partial = Self.repairRegions(source: source, glyphs: glyphs, missing: missing)
            self.missing = partial.missing
            text = partial.text
            entries = partial.entries
            return
        }
        self.missing = missing
        guard !glyphs.isEmpty else {
            text = source
            entries = []
            return
        }
        let lines = ReadrPDFReadingOrder.lines(glyphs, source: source)
        var assembled = ""
        var result: [Entry] = []
        var offset = 0
        for (lineIndex, line) in lines.enumerated() {
            for (wordIndex, word) in line.words.enumerated() {
                if offset > 0 {
                    // A paragraph separator keeps snippets inside the column.
                    let newSection = result.last?.column != line.column
                    assembled.append(newSection ? "\u{2029}" : wordIndex == 0 ? "\n" : " ")
                    offset += 1
                }
                for glyph in word {
                    result.append(Entry(glyph: glyph, logical: NSRange(location: offset, length: glyph.range.length),
                                        line: lineIndex, column: line.column))
                    assembled += glyph.text
                    offset += glyph.range.length
                }
            }
        }
        guard result.count == glyphs.count else {
            text = source
            entries = []
            return
        }
        // Preserve indentation, CRLF, trailing whitespace and repeated spaces
        // when order and word boundaries agree with the text layer.
        let sameOrder = zip(result, glyphs).allSatisfy { $0.glyph.range == $1.range }
        let native = source as NSString
        // Repeated sub-point advances alone can be kerning. Require an
        // independent contradiction before changing an otherwise ordered page.
        let contradicted = zip(result, result.dropFirst()).contains { a, b in
            let start = NSMaxRange(a.glyph.range)
            let gap = b.glyph.range.location - start
            if gap > 0 && a.line == b.line {
                return native.substring(with: NSRange(location: start, length: gap)).contains(where: \.isNewline)
            }
            guard gap == 0, NSMaxRange(a.logical) < b.logical.location else { return false }
            if a.line != b.line { return true }
            let x = a.glyph.bounds, y = b.glyph.bounds
            let distance = max(x.minX - y.maxX, y.minX - x.maxX)
            return distance >= min(x.height, y.height) * 0.12
        }
        if (sameOrder && !contradicted) || !Self.needsOrdering(source) {
            text = source
            entries = result.map { Entry(glyph: $0.glyph, logical: $0.glyph.range, line: $0.line, column: $0.column) }
                .sorted { $0.logical.location < $1.logical.location }
        } else {
            text = assembled
            entries = result
        }
    }

    private static func validated(_ glyphs: [ReadrPDFGlyph], in source: String) -> ([ReadrPDFGlyph], [NSRange]) {
        var next = 0
        var offset = 0
        var valid: [ReadrPDFGlyph] = []
        var missing: [NSRange] = []
        for character in source {
            let length = character.utf16.count
            defer { offset += length }
            if character.isWhitespace { continue }
            while next < glyphs.count && glyphs[next].range.location < offset { next += 1 }
            let range = NSRange(location: offset, length: length)
            if next < glyphs.count, glyphs[next].range == range,
               glyphs[next].text.utf16.elementsEqual(character.utf16) {
                let box = glyphs[next].bounds
                if box.size.width > 0, box.size.height > 0, box.minX.isFinite, box.minY.isFinite,
                   box.maxX.isFinite, box.maxY.isFinite {
                    valid.append(glyphs[next])
                    continue
                }
            }
            missing.append(range)
        }
        return (valid, missing)
    }

    func offset(at point: CGPoint) -> Int? {
        nearest(to: point)?.logical.location
    }

    func bounds(at offset: Int) -> CGRect? {
        entries.first { NSLocationInRange(offset, $0.logical) }?.glyph.bounds
    }

    private func nearest(to point: CGPoint, column: Int? = nil, snap: Bool = false) -> Entry? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        var best: Entry?
        var distance = CGFloat.infinity
        for entry in entries where column == nil || entry.column == column {
            let rect = entry.glyph.bounds
            if !snap && !rect.contains(point) { continue }
            if snap && column == nil && !rect.insetBy(dx: -rect.height, dy: -rect.height / 2).contains(point) { continue }
            let dx = abs(point.x - rect.midX)
            let dy = abs(point.y - rect.midY)
            // A short last line may end far from the finger.
            let score = dy * 2 + dx + (dy > rect.height * 0.65 ? 10000 + dy * 100 : 0)
            if score < distance { distance = score; best = entry }
        }
        return best
    }

    func selection(from start: CGPoint, to end: CGPoint) -> ReadrPDFTextSpan? {
        guard let first = nearest(to: start, snap: true),
              let last = nearest(to: end, column: first.column, snap: true) else { return nil }
        let range = NSUnionRange(first.logical, last.logical)
        guard !entries.contains(where: {
            $0.column != first.column && NSIntersectionRange($0.logical, range).length > 0
        }) else { return nil }
        return span(for: range)
    }

    func ranges(forNative range: NSRange) -> [NSRange] {
        guard range.location >= 0, range.location < source.utf16.count, range.length > 0,
              range.length <= source.utf16.count - range.location else { return [] }
        if !isRepaired { return [range] }
        var result: [NSRange] = []
        for entry in entries where NSIntersectionRange(range, entry.glyph.range).length > 0 {
            if let last = result.last, NSMaxRange(last) == entry.logical.location {
                result[result.count - 1] = NSUnionRange(last, entry.logical)
            } else { result.append(entry.logical) }
        }
        return result
    }

    func span(rectangles: [CGRect]) -> ReadrPDFTextSpan? {
        let found = entries.filter { entry in
            let box = entry.glyph.bounds
            return rectangles.contains { $0.contains(CGPoint(x: box.midX, y: box.midY)) }
        }
        guard let first = found.first, let last = found.last,
              let candidate = span(for: NSUnionRange(first.logical, last.logical)),
              candidate.matches(rectangles: rectangles) else { return nil }
        return candidate
    }

    func span(for range: NSRange) -> ReadrPDFTextSpan? {
        guard range.location >= 0, range.location < text.utf16.count, range.length > 0,
              range.length <= text.utf16.count - range.location,
              !missing.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { return nil }
        let units = text.utf16
        let start = units.index(units.startIndex, offsetBy: range.location)
        let end = units.index(start, offsetBy: range.length)
        guard let literal = String(units[start..<end]) else { return nil }
        var fragments: [ReadrPDFTextSpan.Fragment] = []
        var lines = Set<Int>()
        var line: Int?
        for entry in entries where NSIntersectionRange(range, entry.logical).length > 0 {
            let glyph = entry.glyph
            lines.insert(entry.line)
            if line == entry.line, let last = fragments.last, NSMaxRange(last.range) == glyph.range.location {
                fragments[fragments.count - 1] = .init(range: NSUnionRange(last.range, glyph.range),
                                                       bounds: last.bounds.union(glyph.bounds))
            } else {
                fragments.append(.init(range: glyph.range, bounds: glyph.bounds))
            }
            line = entry.line
        }
        guard !fragments.isEmpty else { return nil }
        return .init(text: literal, range: range, fragments: fragments,
                     rectangles: rectangles(for: range, lines: lines))
    }

    // A partial left-to-right phrase inside a Hebrew line can leave unselected
    // letters between two selected runs. Split there even on a single baseline.
    private func rectangles(for range: NSRange, lines: Set<Int>) -> [CGRect] {
        let rows = Dictionary(grouping: entries.filter { lines.contains($0.line) }, by: \.line)
        var result: [(offset: Int, rect: CGRect)] = []
        for row in rows.values {
            var joining = false
            for entry in row.sorted(by: { $0.glyph.bounds.midX < $1.glyph.bounds.midX }) {
                guard NSIntersectionRange(range, entry.logical).length > 0 else {
                    joining = false
                    continue
                }
                if joining, let last = result.last {
                    result[result.count - 1] = (min(last.offset, entry.logical.location), last.rect.union(entry.glyph.bounds))
                } else {
                    result.append((entry.logical.location, entry.glyph.bounds))
                }
                joining = true
            }
        }
        return result.sorted { $0.offset < $1.offset }.map(\.rect)
    }
}
