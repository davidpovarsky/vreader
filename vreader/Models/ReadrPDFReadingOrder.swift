import Foundation

/// Input rectangles are in PDF page space (larger y is higher on the page).
/// Graphemes already have their native Unicode order within each text run.
enum ReadrPDFReadingOrder {
    private typealias Row = [ReadrPDFGlyph]

    static func lines(_ glyphs: [ReadrPDFGlyph], source: String) -> [ReadrPDFOrderedLine] {
        guard !glyphs.isEmpty, !source.isEmpty else { return [] }
        let rows = baselines(glyphs)
        let rtl = hasHebrew(source)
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
        // Keep list labels, verse numbers and TOC leaders with their entry,
        // including a native line break between the label and its description.
        let margins = Set(rows.filter { hasMargin($0, tokens: tokens) }.compactMap { $0.first?.range })
        let groups = sections(rows, rtl: rtl, source: source as NSString, margins: margins)
        return groups.enumerated().flatMap { column, rows in
            rows.map { row in
                let preserve = row.first.map { margins.contains($0.range) } == true
                let runs = preserve ? [row.sorted { $0.range.location < $1.range.location }] : words(row, tokens: tokens)
                return ReadrPDFOrderedLine(column: column, words: runs)
            }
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

    private static func hasMargin(_ row: Row, tokens: [Int: Int]) -> Bool {
        guard row.contains(where: { hasHebrew($0.text) }) else { return false }
        for edge in [row.first, row.last].compactMap({ $0 }) {
            let run = row.filter { tokens[$0.range.location] == tokens[edge.range.location] }
            let letters = run.filter { $0.text.contains(where: \.isLetter) }
            let number = letters.isEmpty && run.contains { $0.text.contains(where: \.isNumber) }
            let label = letters.count == 1 && run.contains { ".)]״׳".contains($0.text) }
            guard number || label else { continue }
            // An inline verse reference inside a real column is not a margin.
            let ink = run.reduce(CGRect.null) { $0.union($1.bounds) }
            let other = row.filter { tokens[$0.range.location] != tokens[edge.range.location] }
            let body = other.reduce(CGRect.null) { $0.union($1.bounds) }
            if max(ink.minX - body.maxX, body.minX - ink.maxX) >= ink.height
                || row.filter({ ".…·".contains($0.text) }).count >= 3 { return true }
        }
        return false
    }

    private static func sections(_ rows: [Row], rtl: Bool, source: NSString, margins: Set<NSRange>) -> [[Row]] {
        let body = rows.filter { row in !row.contains { margins.contains($0.range) } }
        guard let split = gutter(body, source: source) else { return [rows] }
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
        for (line, row) in rows.enumerated() {
            // A detached folio follows both columns, regardless of alignment.
            if line == rows.count - 1, line > 0, let previous = rows[line - 1].first,
               let first = row.first, previous.bounds.midY - first.bounds.midY > 2 * first.bounds.height,
               row.allSatisfy({ $0.text.allSatisfy(\.isNumber) }) {
                flushColumns()
                if !full.isEmpty { groups.append(full); full = [] }
                groups.append([row])
                continue
            }
            if let first = row.first, margins.contains(first.range) {
                flushColumns()
                full.append(row)
                continue
            }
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
            // A short final footnote line may fit entirely on one side.
            // Keep close continuations of the same size in the spanning block.
            if let previous = full.last?.first?.bounds, let box = row.first?.bounds,
               index == 0 || index == row.count,
               abs(previous.height - box.height) <= previous.height * 0.25,
               previous.midY - box.midY <= previous.height * 2 {
                full.append(row)
                continue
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

    private static func gutter(_ rows: [Row], source: NSString) -> CGFloat? {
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
        var best = 0
        var width: CGFloat = 0
        var split: CGFloat?
        for edge in edges.sorted(by: { $0.x < $1.x }) {
            let gap = edge.x - previous
            if gap > 0, active > 0, active > best || (active == best && gap > width) {
                best = active
                width = gap
                split = (previous + edge.x) / 2
            }
            previous = edge.x
            active += edge.delta
        }
        guard let split else { return nil }
        // A heading and its number can align on several baselines. Require
        // substantial text on both sides and independent native lines across
        // the corridor. Repeated spaces in prose are not a second signal.
        var supported = 0
        for row in rows {
            let index = row.firstIndex { $0.bounds.midX >= split } ?? row.count
            guard index >= 2, row.count - index >= 2,
                  row[index].bounds.minX - row[index - 1].bounds.maxX >= row[index].bounds.height else { continue }
            let left = row[..<index].map(\.range)
            let right = row[index...].map(\.range)
            let a = left.reduce(left[0], NSUnionRange)
            let b = right.reduce(right[0], NSUnionRange)
            let start = min(NSMaxRange(a), NSMaxRange(b))
            let end = max(a.location, b.location)
            let separated = end > start && end <= source.length
                && source.substring(with: NSRange(location: start, length: end - start)).contains(where: \.isNewline)
            if separated { supported += 1 }
        }
        // Staggered lines have no shared row but support the same corridor.
        let left = rows.filter { $0.count >= 2 && ($0.last?.bounds.maxX ?? split) < split }
        let right = rows.filter { $0.count >= 2 && ($0.first?.bounds.minX ?? split) > split }
        // A single short column can face several aligned continuation lines.
        let oneShort = supported == 1 && max(left.count, right.count) >= 3
        return supported >= 2 || oneShort || (left.count >= 2 && right.count >= 2) ? split : nil
    }

    private static func words(_ row: Row, tokens: [Int: Int]) -> [Row] {
        let rtl = row.contains { hasHebrew($0.text) }
        func jumped(_ a: ReadrPDFGlyph, _ b: ReadrPDFGlyph) -> Bool {
            guard NSMaxRange(a.range) < b.range.location else { return false }
            // The glyph at a visual seam may be the trailing comma or period
            // of the right-hand run. Compare the letters on either side.
            func letter(_ g: ReadrPDFGlyph, left: Bool) -> ReadrPDFGlyph? {
                if g.text.contains(where: \.isLetter) { return g }
                guard g.text.allSatisfy(\.isPunctuation) else { return nil }
                let candidates = row.filter { tokens[$0.range.location] == tokens[g.range.location]
                    && $0.text.contains(where: \.isLetter)
                    && (left ? $0.bounds.midX < g.bounds.midX : $0.bounds.midX > g.bounds.midX) }
                return left ? candidates.last : candidates.first
            }
            guard let l = letter(a, left: true), let r = letter(b, left: false) else { return false }
            return hasHebrew(l.text) && hasHebrew(r.text) && NSMaxRange(l.range) < r.range.location
                && l.bounds.midX < r.bounds.midX
        }
        // Mirrored brackets can be at the opposite end of their Latin phrase.
        // Group them by their native token, independently of the physical gap.
        let brackets = "()[]{}<>"
        let byToken = Dictionary(grouping: row) { tokens[$0.range.location] }
        let attached = row.filter { glyph in
            brackets.contains(glyph.text) && byToken[tokens[glyph.range.location]]?.contains {
                !$0.text.isEmpty && !brackets.contains($0.text) && !hasHebrew($0.text)
                    && $0.text.contains { $0.isLetter || $0.isNumber }
            } == true
        }
        let omit = Set(attached.map(\.range))
        let body = row.filter { !omit.contains($0.range) }
        // Justified word spaces must stand out from normal letter tracking.
        let tracking = zip(body, body.dropFirst()).compactMap { a, b -> CGFloat? in
            guard tokens[a.range.location] == tokens[b.range.location] else { return nil }
            return b.bounds.minX - a.bounds.maxX
        }.sorted()
        let baseline = tracking.count >= 2 ? max(0, tracking[tracking.count / 2]) : 0
        let repeated = rtl ? repeatedGaps(body) : []
        let disorder = zip(body, body.dropFirst()).contains { a, b in
            jumped(a, b) && tokens[a.range.location] == tokens[b.range.location]
        }
        var words = [Row]()
        for (index, glyph) in body.enumerated() {
            if let previous = words.last?.last {
                let height = min(previous.bounds.height, glyph.bounds.height)
                let gap = glyph.bounds.minX - previous.bounds.maxX
                let separated = tokens[glyph.range.location] != tokens[previous.range.location]
                // Touching boxes alone never erase native spaces. A glued,
                // reversed run on this same baseline is independent evidence.
                let broken = disorder && abs(gap) < height * 0.007
                    && NSMaxRange(glyph.range) + 1 == previous.range.location
                let boundary = (separated && !broken) || (rtl
                    && (jumped(previous, glyph) || repeated.contains(index) || gap > baseline + height * 0.10))
                if !boundary {
                    words[words.count - 1].append(glyph)
                    continue
                }
            }
            words.append([glyph])
        }
        for mark in attached {
            let token = tokens[mark.range.location]
            if let at = words.indices.first(where: { words[$0].contains { tokens[$0.range.location] == token } }) {
                words[at].append(mark)
            }
        }
        for index in words.indices { words[index].sort { $0.range.location < $1.range.location } }
        guard rtl else { return words }
        words.reverse()
        var start = 0
        for index in 0...words.count {
            guard index == words.count || words[index].contains(where: { hasHebrew($0.text) }) else { continue }
            let part = start..<index
            // Neutral tokens and numbers retain native order relative to
            // complete Latin phrases, whose words read from left to right.
            words[part].sort { $0[0].range.location < $1[0].range.location }
            var run = start
            while run < index {
                let end = (run..<index).first { i in
                    !words[i].contains { $0.text.contains(where: \.isLetter) }
                } ?? index
                if end > run {
                    words[run..<end].sort { a, b in
                        let x = a.first { $0.text.contains(where: \.isLetter) }?.bounds.midX ?? 0
                        let y = b.first { $0.text.contains(where: \.isLetter) }?.bounds.midX ?? 0
                        return x < y
                    }
                }
                run = end + 1
            }
            start = index + 1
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
            // Tiny repeated kerning is common within short words. Require
            // three substantial runs before inferring tight justification.
            let indices = [0] + gaps[start..<end].map(\.index).sorted() + [row.count]
            if end - start >= 2, zip(indices, indices.dropFirst()).allSatisfy({ $1 - $0 >= 3 }) {
                result.formUnion(indices.dropFirst().dropLast())
            }
            start = end
        }
        return result
    }

    private static func hasHebrew(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) || (0xFB1D...0xFB4F).contains($0.value) }
    }
}
