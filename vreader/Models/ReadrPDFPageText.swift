import Foundation

struct ReadrPDFGlyph: Sendable, Equatable {
    let text: String
    let range: NSRange
    let bounds: CGRect
}

/// Shared cursor for live selections and recorded PDFKit responses. An
/// empty selection for a separator does not mean a missing printed glyph.
struct ReadrPDFGlyphCapture {
    private let source: String
    private var index: String.Index
    private var offset = 0
    private(set) var glyphs = [ReadrPDFGlyph]()

    init(_ source: String) {
        self.source = source
        index = source.startIndex
    }

    mutating func advance(until deadline: ContinuousClock.Instant? = nil,
                          selection: (NSRange) -> (String, CGRect)?) -> Bool {
        var remaining = 64
        while index < source.endIndex {
            let character = source[index]
            index = source.index(after: index)
            let range = NSRange(location: offset, length: character.utf16.count)
            offset += range.length
            if !character.isWhitespace, let (text, bounds) = selection(range),
               text.utf16.elementsEqual(character.utf16) {
                glyphs.append(.init(text: text, range: range, bounds: bounds))
            }
            remaining -= 1
            if let deadline, remaining == 0 || ContinuousClock.now >= deadline { return false }
        }
        return true
    }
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
    let isRepaired: Bool
    let needsRangeMapping: Bool
    let sectionBreaks: [Int]
    private let missingNative: [NSRange]
    private let missing: [NSRange]
    var estimatedBytes: Int {
        512 + 2 * (source.utf8.count + text.utf8.count)
            + entries.count * (MemoryLayout<Entry>.stride + 64) + missing.count * 32 + sectionBreaks.count * 8
    }

    static func needsOrdering(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter { $0.properties.isAlphabetic }
        let hebrew = letters.filter { (0x0590...0x05FF).contains($0.value) || (0xFB1D...0xFB4F).contains($0.value) }
        return !hebrew.isEmpty && hebrew.count * 2 >= letters.count
    }

    init(source: String, glyphs: [ReadrPDFGlyph]) {
        self.source = source
        let (glyphs, missing) = Self.validated(glyphs, in: source)
        missingNative = missing
        let layout = ReadrPDFPageAssembly(source: source, glyphs: glyphs, holes: missing)
        text = Self.needsOrdering(source)
            ? ReadrPDFBrackets.restored(in: layout.text, entries: layout.entries) : layout.text
        entries = layout.entries
        self.missing = layout.holes
        sectionBreaks = layout.sectionBreaks
        // Bracket substitutions change the copy text but leave native spaces
        // in place. Remapping through glyphs would drop those spaces.
        needsRangeMapping = !source.utf16.elementsEqual(layout.text.utf16)
            || layout.entries.contains { $0.glyph.range != $0.logical }
        isRepaired = needsRangeMapping || !source.utf16.elementsEqual(text.utf16)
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
        return selectionSpan(for: range)
    }

    /// An interior hole needs one native fragment spanning it, with both
    /// endpoints known. PDFKit then checks the entire run's string and bounds.
    func selectionSpan(for range: NSRange) -> ReadrPDFTextSpan? {
        if let strict = span(for: range) { return strict }
        guard let candidate = span(for: range, bridgingInterior: true),
              bounds(at: range.location) != nil, bounds(at: NSMaxRange(range) - 1) != nil,
              canVerifyDrag(candidate) else { return nil }
        return candidate
    }

    func ranges(forNative range: NSRange) -> [NSRange] {
        guard range.location >= 0, range.location < source.utf16.count, range.length > 0,
              range.length <= source.utf16.count - range.location,
              !missingNative.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { return [] }
        if !needsRangeMapping { return [range] }
        lazy var original = source as NSString
        lazy var assembled = text as NSString
        // Glyph capture omits spaces. Bridge only identical gaps whose two
        // neighbours stayed in native order on the same physical line.
        func preservesWhitespace(from previous: Entry?, to next: Entry) -> Bool {
            guard let previous, previous.line == next.line, previous.column == next.column else { return false }
            let native = NSMaxRange(previous.glyph.range), logical = NSMaxRange(previous.logical)
            let length = next.glyph.range.location - native
            guard length > 0, next.logical.location - logical == length else { return false }
            return (0..<length).allSatisfy { offset in
                let unit = original.character(at: native + offset)
                return unit == assembled.character(at: logical + offset)
                    && Unicode.Scalar(unit).map(CharacterSet.whitespaces.contains) == true
            }
        }

        var result: [NSRange] = []
        var previous: Entry?
        for entry in entries where NSIntersectionRange(range, entry.glyph.range).length > 0 {
            defer { previous = entry }
            if let last = result.last, NSMaxRange(last) == entry.logical.location
                || preservesWhitespace(from: previous, to: entry) {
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
              let candidate = selectionSpan(for: NSUnionRange(first.logical, last.logical)),
              candidate.matches(rectangles: rectangles) else { return nil }
        return candidate
    }

    func span(for range: NSRange) -> ReadrPDFTextSpan? {
        span(for: range, bridgingInterior: false)
    }

    private func span(for range: NSRange, bridgingInterior: Bool) -> ReadrPDFTextSpan? {
        guard range.location >= 0, range.location < text.utf16.count, range.length > 0,
              range.length <= text.utf16.count - range.location,
              bridgingInterior || !missing.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { return nil }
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
            if line == entry.line, let last = fragments.last,
               NSMaxRange(last.range) == glyph.range.location || (bridgingInterior
                && NSMaxRange(last.range) < glyph.range.location
                && missingNative.contains(where: {
                    $0.location >= NSMaxRange(last.range) && $0.location < glyph.range.location
                })) {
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
