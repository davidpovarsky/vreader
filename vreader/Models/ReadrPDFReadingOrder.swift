import Foundation

/// Input rectangles are in PDF page space (larger y is higher on the page).
/// Graphemes already have their native Unicode order within each text run.
enum ReadrPDFReadingOrder {
    private typealias Row = [ReadrPDFGlyph]

    static func lines(_ glyphs: [ReadrPDFGlyph], source: String) -> [ReadrPDFOrderedLine] {
        guard !glyphs.isEmpty, !source.isEmpty else { return [] }
        let rows = baselines(glyphs)
        let rtl = hasHebrew(source)
        let groups = sections(rows, rtl: rtl)
        // A source gap between consecutive graphemes was whitespace. Neighbours
        // in visual order can be at opposite ends of two such native words.
        var tokens = [Int: Int]()
        var end = 0
        var token = 0
        for glyph in glyphs.sorted(by: { $0.range.location < $1.range.location }) {
            if glyph.range.location > end { token += 1 }
            tokens[glyph.range.location] = token
            end = NSMaxRange(glyph.range)
        }
        return groups.enumerated().flatMap { column, rows in
            rows.map { ReadrPDFOrderedLine(column: column, words: words($0, tokens: tokens)) }
        }
    }

    private static func baselines(_ glyphs: Row) -> [Row] {
        var rows = [Row]()
        for glyph in glyphs.sorted(by: { $0.bounds.midY > $1.bounds.midY }) {
            // Small references share the body baseline. Anchoring each row
            // at its first glyph prevents cumulative drift into the next row.
            if let anchor = rows.last?.first?.bounds,
               anchor.midY - glyph.bounds.midY < max(anchor.height, glyph.bounds.height) * 0.45 {
                rows[rows.count - 1].append(glyph)
            } else {
                rows.append([glyph])
            }
        }
        return rows.map { row in row.sorted { $0.bounds.midX < $1.bounds.midX } }
    }

    private static func sections(_ rows: [Row], rtl: Bool) -> [[Row]] {
        guard let split = gutter(rows) else { return [rows] }
        var groups = [[Row]]()
        var left = [Row]()
        var right = [Row]()
        var full = [Row]()
        func flushColumns() {
            for column in rtl ? [right, left] : [left, right] where !column.isEmpty {
                groups.append(column)
            }
            left = []
            right = []
        }
        for row in rows {
            let index = row.firstIndex { $0.bounds.midX >= split } ?? row.count
            if index > 0, index < row.count {
                let a = row[index - 1].bounds
                let b = row[index].bounds
                if b.minX - a.maxX < min(a.height, b.height) {
                    // A line running through the gutter closes the preceding
                    // two-column block (e.g. full-width footnotes).
                    flushColumns()
                    full.append(row)
                    continue
                }
            }
            if !full.isEmpty {
                groups.append(full)
                full = []
            }
            if index > 0 { left.append(Array(row[..<index])) }
            if index < row.count { right.append(Array(row[index...])) }
        }
        flushColumns()
        if !full.isEmpty { groups.append(full) }
        return groups
    }

    private static func gutter(_ rows: [Row]) -> CGFloat? {
        guard rows.count > 1 else { return nil }
        let page = rows.reduce(CGRect.null) { page, row in
            row.reduce(page) { $0.union($1.bounds) }
        }
        // Find the widest recurring corridor in the middle half of the body.
        // One large justified space or a title cannot establish two columns.
        var edges = [(x: CGFloat, delta: Int)]()
        func addGap(_ a: CGRect, _ b: CGRect) {
            let left = max(a.maxX, page.midX - page.width * 0.25)
            let right = min(b.minX, page.midX + page.width * 0.25)
            if right - left >= min(a.height, b.height) * 1.2 {
                edges.append((left, 1))
                edges.append((right, -1))
            }
        }
        for row in rows {
            for (a, b) in zip(row, row.dropFirst()) { addGap(a.bounds, b.bounds) }
        }
        // The two columns can start on different baselines. Count a facing
        // pair once when their vertical extents overlap.
        for (a, b) in zip(rows, rows.dropFirst()) {
            guard let last = a.last?.bounds, let first = b.first?.bounds,
                  last.minY < first.maxY else { continue }
            if last.maxX < page.midX, first.minX > page.midX {
                addGap(last, first)
            } else if let end = b.last?.bounds, let start = a.first?.bounds,
                      end.maxX < page.midX, start.minX > page.midX {
                addGap(end, start)
            }
        }
        var previous: CGFloat = 0
        var active = 0
        var best = 1
        var width: CGFloat = 0
        var split: CGFloat?
        for edge in edges.sorted(by: { $0.x < $1.x }) {
            let gap = edge.x - previous
            if gap > 0, active > 1, active > best || (active == best && gap > width) {
                best = active
                width = gap
                split = (previous + edge.x) / 2
            }
            previous = edge.x
            active += edge.delta
        }
        return split
    }

    private static func words(_ row: Row, tokens: [Int: Int]) -> [Row] {
        let rtl = row.contains { hasHebrew($0.text) }
        let repeated = rtl ? repeatedGaps(row) : []
        var words = [Row]()
        for (index, glyph) in row.enumerated() {
            if let previous = words.last?.last {
                let height = min(previous.bounds.height, glyph.bounds.height)
                let gap = glyph.bounds.minX - previous.bounds.maxX
                let separated = tokens[glyph.range.location] != tokens[previous.range.location]
                // Scanning left-to-right within Hebrew, indices decrease.
                // A jump forward reveals adjacent runs even with zero gap.
                let jump = NSMaxRange(previous.range) < glyph.range.location
                    && previous.bounds.midX < glyph.bounds.midX
                    && hasHebrew(previous.text) && hasHebrew(glyph.text)
                let boundary = rtl
                    ? jump || repeated.contains(index) || gap > height * 0.10
                        || (separated && abs(gap) > height * 0.007)
                    : separated
                if !boundary {
                    words[words.count - 1].append(glyph)
                    continue
                }
            }
            words.append([glyph])
        }
        for index in words.indices {
            words[index].sort { $0.range.location < $1.range.location }
        }
        guard rtl else { return words }
        words.reverse()
        // Reversing whole words preserves Hebrew punctuation and graphemes.
        // Keep embedded left-to-right phrases and digits in visual x order.
        var start = 0
        for index in 0...words.count {
            if index == words.count || words[index].contains(where: { hasHebrew($0.text) }) {
                words[start..<index].reverse()
                start = index + 1
            }
        }
        return words
    }

    /// A tightly justified line can have sub-point or negative word spaces.
    /// Look for repeated advances, leaving isolated kerning and uniform
    /// inter-letter tracking alone. The set contains right-hand glyph indices.
    private static func repeatedGaps(_ row: Row) -> Set<Int> {
        guard let height = row.first?.bounds.height, row.count > 3 else { return [] }
        let epsilon = height * 0.007
        var gaps = [(index: Int, width: CGFloat)]()
        for index in 1..<row.count {
            let gap = row[index].bounds.minX - row[index - 1].bounds.maxX
            if abs(gap) > epsilon, abs(gap) < height * 0.4 {
                gaps.append((index, gap))
            }
        }
        gaps.sort { $0.width < $1.width }
        var result = Set<Int>()
        var start = 0
        while start < gaps.count {
            var end = start + 1
            while end < gaps.count, gaps[end].width - gaps[start].width < epsilon {
                end += 1
            }
            if end - start >= 2, (end - start) * 2 < row.count {
                for gap in gaps[start..<end] { result.insert(gap.index) }
            }
            start = end
        }
        return result
    }

    private static func hasHebrew(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) || (0xFB1D...0xFB4F).contains($0.value) }
    }
}
