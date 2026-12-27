import Foundation

/// Input rectangles are in PDF page space (larger y is higher on the page).
/// Graphemes already have their native Unicode order within each text run.
enum ReadrPDFReadingOrder {
    private typealias Row = [ReadrPDFGlyph]

    static func lines(_ glyphs: [ReadrPDFGlyph], source: String) -> [ReadrPDFOrderedLine] {
        guard !glyphs.isEmpty, !source.isEmpty else { return [] }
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
        let groups = commentary(glyphs, rtl: rtl, source: source as NSString)
            ?? sections(baselines(glyphs), rtl: rtl, source: source as NSString)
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

    private static func sections(_ rows: [Row], rtl: Bool, source: NSString) -> [[Row]] {
        guard let split = gutter(rows, source: source) else { return [rows] }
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

    private enum GutterEvidence: Int {
        case none, isolated, compact, strong, parallel

        var isStrong: Bool { self == .strong || self == .parallel }
    }

    // Index references can repeat or restart. Judge the entire margin
    // before trusting the order in which the PDF emitted its columns.
    private static func numbered(_ sides: [ArraySlice<ReadrPDFGlyph>], leadingText: Bool) -> Bool {
        guard sides.count >= 2 else { return false }
        var numerals = 0
        var explicit = false
        for side in sides {
            let raw = side.sorted { $0.range.location < $1.range.location }.map(\.text).joined()
            let word = raw.filter { $0.isLetter || $0.isNumber }
            guard !word.isEmpty else { continue }
            if word.allSatisfy(\.isNumber) {
                explicit = true
            } else if word.first?.isASCII == true {
                guard word.uppercased().wholeMatch(of: #/M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})/#) != nil
                else { continue }
            } else {
                guard word.wholeMatch(of: #/[קרשת]*(טו|טז|[יכלמנסעפצ]?[אבגדהוזחט]?)/#) != nil else { continue }
            }
            numerals += 1
            if raw != word { explicit = true }
        }
        // Without numeral notation, keep the ordinary gutter vote if the
        // column also contains prose. Bare words can be short verse.
        return explicit ? numerals * 2 > sides.count : !leadingText && numerals == sides.count
    }

    private static func prose(_ line: String) -> Bool {
        let lengths = line.split(whereSeparator: \.isWhitespace).map { $0.filter(\.isLetter).count }
        return lengths.filter { $0 >= 3 }.count >= 2 || lengths.filter { $0 >= 2 }.count >= 3
    }

    // Find uninterrupted vertical gaps before grouping by baseline. Body
    // text and either margin can have entirely different line spacings.
    private static func commentary(_ glyphs: Row, rtl: Bool, source: NSString) -> [[Row]]? {
        guard rtl else { return nil }
        let sorted = glyphs.sorted { $0.bounds.minX < $1.bounds.minX }
        guard let first = sorted.first else { return nil }
        var edge = first.bounds
        var columns: [Row] = [[first]]
        for glyph in sorted.dropFirst() {
            let box = glyph.bounds
            if box.minX - edge.maxX >= min(edge.height, box.height) * 1.2 {
                guard columns.count < 3 else { return nil }
                columns.append([])
            }
            columns[columns.count - 1].append(glyph)
            if box.maxX > edge.maxX { edge = box }
        }
        guard columns.count > 1 else { return nil }
        let blocks = columns.reversed().map(baselines)
        guard blocks.allSatisfy({ $0.count >= 3 }) else { return nil }
        var previous: (native: Range<Int>, span: ClosedRange<CGFloat>, step: CGFloat)?
        for block in blocks {
            let boxes = block.map { $0.reduce(CGRect.null) { $0.union($1.bounds) } }
            let h = boxes[0].height, step = boxes[0].minY - boxes[1].minY
            // Every row must belong to this flow. A single detached block,
            // heading or folio leaves the page to ordinary section handling.
            guard step > h * 0.25, step <= 2 * h,
                  boxes.allSatisfy({ abs($0.maxX - boxes[0].maxX) <= h * 0.5 }),
                  zip(boxes, boxes.dropFirst()).allSatisfy({ abs($0.minY - $1.minY - step) <= h * 0.25 })
            else { return nil }
            let start = block[0].map(\.range.location).min() ?? 0
            var end = start, proseLines = 0
            for row in block {
                let range = row.dropFirst().reduce(row[0].range) { NSUnionRange($0, $1.range) }
                let line = source.substring(with: range)
                guard range.location >= end, line.contains(where: \.isLetter), !line.contains(where: \.isNewline),
                      source.substring(with: source.lineRange(for: range))
                        .trimmingCharacters(in: .whitespacesAndNewlines) == line else { return nil }
                if prose(line) { proseLines += 1 }
                end = NSMaxRange(range)
            }
            guard proseLines * 3 >= block.count * 2 else { return nil }
            let native = start..<end, span = boxes[boxes.count - 1].minY...boxes[0].minY
            // With interleaved native ranges, matching line spacing and
            // baselines could simply be labels beside their paragraphs.
            if let prior = previous {
                guard span.overlaps(prior.span) else { return nil }
                if native.overlaps(prior.native), abs(step - prior.step) < 0.1 * h,
                   abs((span.upperBound - prior.span.upperBound).remainder(dividingBy: step)) < 0.25 * h {
                    return nil
                }
            }
            previous = (native, span, step)
        }
        return blocks
    }

    // Facing lines need text on both sides. A leader and folio can have
    // separate native runs and a wide gap without any second text flow.
    private static func evidence(_ row: Row, at i: Int, source: NSString) -> GutterEvidence {
        guard i >= 2, row.count - i >= 2 else { return .none }
        let gap = row[i].bounds.minX - row[i - 1].bounds.maxX
        guard gap >= row[i].bounds.height else { return .none }
        let left = row[..<i], right = row[i...]
        guard left.contains(where: { $0.text.contains(where: \.isLetter) }),
              right.contains(where: { $0.text.contains(where: \.isLetter) }) else { return .none }
        let a = left.dropFirst().reduce(left[0].range) { NSUnionRange($0, $1.range) }
        let b = right.dropFirst().reduce(right[i].range) { NSUnionRange($0, $1.range) }
        let start = min(NSMaxRange(a), NSMaxRange(b)), end = max(a.location, b.location)
        guard end > start, end <= source.length,
              source.rangeOfCharacter(from: .newlines, options: [],
                range: NSRange(location: start, length: end - start)).location != NSNotFound else { return .none }

        func multipleRuns(_ side: ArraySlice<ReadrPDFGlyph>, _ span: NSRange) -> Bool {
            span.length > side.reduce(0) { $0 + $1.range.length }
                || zip(side, side.dropFirst()).contains { NSMaxRange($0.range) < $1.range.location }
        }
        let leftRuns = multipleRuns(left, a), rightRuns = multipleRuns(right, b)

        // For compact parallel lines, compare the continuous text facing
        // the gap. A detached run beyond that text cannot change its width.
        func ink(_ indices: some Sequence<Int>) -> CGFloat {
            var width: CGFloat = 0
            var previous: CGRect?
            for index in indices {
                let glyph = row[index], box = glyph.bounds
                if let p = previous, max(p.minX - box.maxX, box.minX - p.maxX) >= box.height { break }
                if glyph.text.contains(where: { $0.isLetter || $0.isNumber }) { width += box.width }
                previous = box
            }
            return width
        }
        let x = ink(left.indices.reversed()), y = ink(right.indices)
        // At an outer margin, two runs can be a label and its number.
        // Require comparable continuous text on both sides of the gap.
        if leftRuns && rightRuns { return min(x, y) * 2 >= max(x, y) ? .parallel : .strong }
        let height = row[i].bounds.height
        if min(x, y) >= max(gap * 0.3, max(x, y) * 0.9, height * 2) { return .strong }
        // A narrower flow needs repeated facing lines. A short word
        // stranded across a gap much wider than itself is ambiguous.
        func continuous(_ side: ArraySlice<ReadrPDFGlyph>, _ runs: Bool, _ width: CGFloat) -> Bool {
            if runs { return true }
            return side.allSatisfy { $0.text.allSatisfy(\.isLetter) }
                && (width >= 2 * height || (side.count >= 3 && gap <= 2 * width))
        }
        if continuous(left, leftRuns, x) && continuous(right, rightRuns, y) { return .compact }
        // A wide stanza gap can dwarf a three-letter word. Only native
        // column-major order can corroborate these otherwise isolated runs.
        return left.count >= 3 && right.count >= 3 ? .isolated : .none
    }

    private static func gutter(_ rows: [Row], source: NSString) -> CGFloat? {
        guard rows.count > 1 else { return nil }
        let page = rows.reduce(CGRect.null) { page, row in
            row.reduce(page) { $0.union($1.bounds) }
        }
        // Find a recurring corridor between independent text flows.
        // One large justified space or a title cannot establish two columns.
        var edges = [(x: CGFloat, delta: Int)]()
        // Outside the centre, retain the existing exception for comparable
        // facing blocks when a heading or footnote spans the gutter.
        func addGap(_ a: CGRect, _ b: CGRect, parallel: Bool = false) {
            let left = parallel ? a.maxX : max(a.maxX, page.midX - page.width / 4)
            let right = parallel ? b.minX : min(b.minX, page.midX + page.width / 4)
            if right - left >= min(a.height, b.height) * 1.2 {
                edges.append((left, 1))
                edges.append((right, -1))
            }
        }
        // One vote per baseline. Prefer two full text blocks to a wide
        // indentation inside one of them, even if that space is wider.
        for row in rows {
            func imbalance(_ i: Int) -> CGFloat {
                let left = row[i - 1].bounds.maxX - row[0].bounds.minX
                let right = row[row.count - 1].bounds.maxX - row[i].bounds.minX
                return abs(left - right)
            }
            var best: (index: Int, strength: GutterEvidence)?
            for i in row.indices.dropFirst() {
                let a = row[i - 1].bounds, b = row[i].bounds
                guard b.minX - a.maxX >= min(a.height, b.height) * 1.2 else { continue }
                let strength = evidence(row, at: i, source: source)
                guard strength != .none else { continue }
                // A wide indent can cross into the centre even when the
                // margin contains just one word and a number.
                let centre = (a.maxX + b.minX) / 2
                if strength != .parallel && abs(centre - page.midX) > page.width / 4 {
                    let side = centre < page.midX ? row[..<i] : row[i...]
                    let span = side.dropFirst().reduce(side[side.startIndex].range) { NSUnionRange($0, $1.range) }
                    guard prose(source.substring(with: span)) else { continue }
                }
                if let current = best {
                    if strength.rawValue < current.strength.rawValue { continue }
                    if strength == current.strength && imbalance(i) >= imbalance(current.index) { continue }
                }
                best = (i, strength)
            }
            if let best {
                addGap(row[best.index - 1].bounds, row[best.index].bounds, parallel: best.strength == .parallel)
            }
        }
        // The two columns can start on different baselines. Count a facing
        // pair once when their vertical extents overlap.
        for (a, b) in zip(rows, rows.dropFirst()) {
            guard let last = a.last?.bounds, let first = b.first?.bounds,
                  last.minY < first.maxY else { continue }
            if last.maxX < page.midX, first.minX > page.midX,
               evidence(a + b, at: a.count, source: source).isStrong {
                addGap(last, first)
            } else if let end = b.last?.bounds, let start = a.first?.bounds,
                      end.maxX < page.midX, start.minX > page.midX,
                      evidence(b + a, at: b.count, source: source).isStrong {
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
        // Keep all facing rows for the margin check, including short numerals.
        var firstSide = [ArraySlice<ReadrPDFGlyph>]()
        var secondSide = [ArraySlice<ReadrPDFGlyph>]()
        var supported = 0, facing = 0, longest = 0, candidates = 0
        for row in rows {
            let i = row.firstIndex { $0.bounds.midX >= split } ?? row.count
            guard i > 0, i < row.count else { continue }
            if row[i].bounds.minX - row[i - 1].bounds.maxX >= row[i].bounds.height {
                firstSide.append(row[..<i])
                secondSide.append(row[i...])
            }
            switch evidence(row, at: i, source: source) {
            case .parallel, .strong:
                supported += 1
                facing += 1
            case .compact:
                facing += 1
            case .isolated:
                facing = 0
            case .none:
                facing = 0
                continue
            }
            candidates += 1
            longest = max(longest, facing)
        }
        // With native column-major order even a short passage has an
        // independent witness. Interleaved weak rows still need more support.
        func precedes(_ a: [ArraySlice<ReadrPDFGlyph>], _ b: [ArraySlice<ReadrPDFGlyph>]) -> Bool {
            guard let end = a.joined().lazy.map({ $0.range.location }).max(),
                  let start = b.joined().lazy.map({ $0.range.location }).min() else { return false }
            return end < start
        }
        let leftFirst = precedes(firstSide, secondSide), rightFirst = precedes(secondSide, firstSide)
        guard !numbered(firstSide, leadingText: leftFirst), !numbered(secondSide, leadingText: rightFirst) else {
            return nil
        }
        if longest >= 5 || (longest >= 3 && supported > 0) { return split }
        if candidates >= 3 && (leftFirst || rightFirst) {
            return split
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
        if rtl, let runs = overlappingRuns(row, tokens: tokens) { return runs }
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

    // PDFKit can stretch both end glyphs of a reversed join across
    // neighbouring letters. The shared edge still faces the wrong way.
    // Split in native order before those oversized boxes can mix the runs.
    private static func overlappingRuns(_ row: Row, tokens: [Int: Int]) -> [Row]? {
        guard zip(row, row.dropFirst()).contains(where: {
            $0.bounds.intersection($1.bounds).width > min($0.bounds.width, $1.bounds.width) / 2
        }), row.allSatisfy({ hasHebrew($0.text) || $0.text.allSatisfy(\.isPunctuation) }) else { return nil }
        var runs = [Row]()
        var joined = false
        for g in row.sorted(by: { $0.range.location < $1.range.location }) {
            if let last = runs.last?.last, tokens[last.range.location] == tokens[g.range.location] {
                if abs(last.bounds.maxX - g.bounds.minX) > 0.001 * g.bounds.height {
                    runs[runs.count - 1].append(g)
                    continue
                }
                joined = true
            }
            runs.append([g])
        }
        guard joined, runs.allSatisfy({ $0.count >= 2 && $0.contains { hasHebrew($0.text) } }) else { return nil }
        let centers = runs.map { run in run.reduce(CGFloat.zero) { $0 + $1.bounds.midX } / CGFloat(run.count) }
        guard zip(centers, centers.dropFirst()).allSatisfy(<) else { return nil }
        return runs.reversed()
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
