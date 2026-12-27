import Foundation

struct ReadrPDFPageContent: Sendable {
    let text: String
    let sectionBreaks: [Int]
}

/// Geometry proposes a layout. Only a contradiction on an individual line
/// permits replacing its native text. Keep the physical IDs even on a veto.
struct ReadrPDFPageAssembly {
    typealias Glyph = ReadrPDFGlyph
    typealias Entry = ReadrPDFPageText.Entry
    private(set) var text = ""
    private(set) var entries = [Entry]()
    private(set) var holes = [NSRange]()
    private(set) var sectionBreaks = [Int]()

    private struct Line {
        let id: Int
        let column: Int
        let words: [[Glyph]]
        let native: [Glyph]
        let range: NSRange
        let damaged: Bool

        var proposed: [Glyph] { words.flatMap { $0 } }

        // A complete Hebrew run proceeds left, but its next run starts
        // entirely to the right. Latin and numeric islands are not evidence.
        var reversed: Bool {
            guard !damaged else { return false }
            let hebrew = words.compactMap { word -> (x: CGFloat, start: Int)? in
                let ink = word.filter { ReadrPDFPageText.needsOrdering($0.text) }
                guard let first = ink.first, let last = ink.last,
                      first.bounds.midX >= last.bounds.midX else { return nil }
                return (first.bounds.midX, first.range.location)
            }
            return zip(hebrew, hebrew.dropFirst()).contains {
                $0.x > $1.x && $0.start > $1.start
            }
        }

        var box: CGRect { native.reduce(.null) { $0.union($1.bounds) } }

        // Tracking can repeat on aligned lines too. Require actual spaces
        // or a Hebrew final letter inside the purported single word.
        func inferredSpaces(aligned: Bool) -> Set<Int> {
            guard !damaged, words.count >= 3 else { return [] }
            var finalLetters = Set<Int>()
            var samples: [(start: Int, gap: CGFloat, explicit: Bool)] = []
            for (a, b) in zip(words, words.dropFirst()) {
                guard let last = a.last, let first = b.first, a.count >= 2, b.count >= 2,
                      NSMaxRange(last.range) <= first.range.location,
                      ReadrPDFPageText.needsOrdering(a.map(\.text).joined()),
                      ReadrPDFPageText.needsOrdering(b.map(\.text).joined()) else { continue }
                let advance = last.bounds.minX - first.bounds.maxX
                if NSMaxRange(last.range) == first.range.location {
                    let before = a[a.count - 2].bounds.minX - last.bounds.maxX
                    let after = first.bounds.minX - b[1].bounds.maxX
                    guard ReadrPDFJustifiedSpacing.allowsBreak(after: last, before: first),
                          max(abs(before), abs(after)) * 2 < abs(advance) else { continue }
                }
                let gap = advance / last.bounds.height
                if let letter = last.text.unicodeScalars.first, "ךםןףץ".unicodeScalars.contains(letter) {
                    finalLetters.insert(first.range.location)
                }
                samples.append((first.range.location, gap, NSMaxRange(last.range) < first.range.location))
            }
            var result = Set<Int>()
            for sample in samples where !sample.explicit && abs(sample.gap) > 0.007 {
                let matching = samples.filter { abs($0.gap - sample.gap) < 0.015 }
                if matching.filter(\.explicit).count >= 2
                    || (aligned && matching.count >= 2 && matching.contains { finalLetters.contains($0.start) }) {
                    result.insert(sample.start)
                }
            }
            return result
        }

        // Movement of two runs cannot justify changing tracking *inside*
        // either run. Reuse each native separator at the corresponding gap.
        func reordered(_ source: NSString, inferred: Set<Int>) -> [(String, Glyph)] {
            var separators = [Int: String]()
            for (a, b) in zip(native, native.dropFirst()) {
                let start = NSMaxRange(a.range)
                if start < b.range.location {
                    let raw = source.substring(with: NSRange(location: start, length: b.range.location - start))
                    separators[b.range.location] = raw.allSatisfy(\.isWhitespace) && !raw.contains(where: \.isNewline) ? raw : " "
                }
            }
            var result = [(String, Glyph)]()
            var previous: Glyph?
            var runStart = 0
            for glyph in proposed {
                var separator = ""
                if let prior = previous {
                    if NSMaxRange(prior.range) == glyph.range.location {
                        if inferred.contains(glyph.range.location) { separator = " " }
                    } else if glyph.range.location < prior.range.location {
                        separator = separators[runStart] ?? " "
                    } else {
                        separator = separators[glyph.range.location] ?? " "
                    }
                }
                if previous == nil || !separator.isEmpty { runStart = glyph.range.location }
                result.append((separator, glyph))
                previous = glyph
            }
            return result
        }
    }

    private static func nativeJoins(_ glyphs: [Glyph]) -> (breaks: Set<Int>, raised: Set<Int>) {
        // Adjacent native runs can sit on different baselines inside a
        // single word. Only separate two comparable rows of body text.
        var breaks = Set<Int>(), raised = Set<Int>()
        for i in glyphs.indices.dropFirst() {
            let a = glyphs[i - 1], b = glyphs[i]
            guard NSMaxRange(a.range) == b.range.location else { continue }
            let height = max(a.bounds.height, b.bounds.height)
            let dy = abs(a.bounds.midY - b.bounds.midY)
            if min(a.bounds.height, b.bounds.height) < height * 0.9 {
                // A raised run can overlap the preceding line. Its native
                // continuation outweighs that line's apparent word order.
                let smaller = a.bounds.height < b.bounds.height ? a : b
                if dy > height * 0.45 && smaller.bounds.midY == max(a.bounds.midY, b.bounds.midY) {
                    raised.insert(smaller.range.location)
                }
                continue
            }
            guard dy >= height * 0.9, i >= 2, i + 1 < glyphs.count else { continue }
            func body(_ first: Glyph, _ last: Glyph) -> Bool {
                NSMaxRange(first.range) == last.range.location
                    && abs(first.bounds.midY - last.bounds.midY) < height * 0.25
                    && min(first.bounds.height, last.bounds.height) >= height * 0.9
                    && first.text.contains(where: \.isLetter) && last.text.contains(where: \.isLetter)
            }
            if body(glyphs[i - 2], a) && body(b, glyphs[i + 1]) { breaks.insert(b.range.location) }
        }
        return (breaks, raised)
    }

    init(source: String, glyphs: [Glyph], holes: [NSRange]) {
        let original = source as NSString
        let layout = ReadrPDFReadingOrder.lines(glyphs, source: source)
        let leading = Dictionary(uniqueKeysWithValues: holes.map { (NSMaxRange($0), $0) })
        let trailing = Dictionary(uniqueKeysWithValues: holes.map { ($0.location, $0) })
        // Only the nearest visible run on the same native line can own
        // an unpositioned word. A physical row may lack a native newline.
        var edges = [Int: NSRange]()
        var cursor = 0
        for hole in holes {
            while cursor < glyphs.count && glyphs[cursor].range.location < hole.location { cursor += 1 }
            let line = original.lineRange(for: hole)
            let before = cursor > 0 ? glyphs[cursor - 1].range.location : NSNotFound
            let after = cursor < glyphs.count ? glyphs[cursor].range.location : NSNotFound
            let hasBefore = NSLocationInRange(before, line)
            let hasAfter = NSLocationInRange(after, line)
            if hasBefore != hasAfter {
                let key = hasBefore ? before : after
                edges[key] = NSUnionRange(edges[key] ?? hole, hole)
            }
        }
        let (breaks, raised) = Self.nativeJoins(glyphs)
        var ids = [Int: (line: Int, column: Int)]()
        let lines = layout.enumerated().compactMap { index, row -> Line? in
            let native = row.words.flatMap { $0 }.sorted { $0.range.location < $1.range.location }
            guard let first = native.first, let last = native.last else { return nil }
            // A missing letter abutting a word travels with its native run,
            // never with the separator between two reordered columns.
            var range = NSUnionRange(first.range, last.range)
            while let before = leading[range.location] { range = NSUnionRange(before, range) }
            while let after = trailing[NSMaxRange(range)] { range = NSUnionRange(range, after) }
            if let prefix = edges[first.range.location] { range = NSUnionRange(range, prefix) }
            if let suffix = edges[last.range.location] { range = NSUnionRange(range, suffix) }
            for g in native { ids[g.range.location] = (index, row.column) }
            let damaged = holes.contains { NSIntersectionRange(range, $0).length > 0 }
                || (!raised.isEmpty && native.contains { raised.contains($0.range.location) })
            return Line(id: index, column: row.column, words: row.words, native: native,
                        range: range, damaged: damaged)
        }
        let native = lines.sorted { $0.range.location < $1.range.location }
        // A producer may emit vertical strips of words. Enclosing ranges
        // then overlap, even though the individual native glyphs are unique.
        var interleaved = false
        var verified = true
        var previousEnd = 0
        var ends = [Int]()
        var region = [Int: Int]()
        var regionStart = 0
        for (i, line) in native.enumerated() {
            if line.range.location >= previousEnd { regionStart = i }
            region[line.id] = regionStart
            let end = NSMaxRange(line.range)
            if line.range.location < previousEnd || (i + 1 < native.count && native[i + 1].range.location < end) {
                interleaved = true
                if !line.reversed { verified = false }
            }
            previousEnd = max(previousEnd, end)
            ends.append(previousEnd)
        }
        let unplaced = holes.contains { hole in
            hole.location > (native.first?.range.location ?? 0) && hole.location < previousEnd
                && !native.contains { NSLocationInRange(hole.location, $0.range) }
        }
        var offset = 0
        func copy(_ start: Int, _ end: Int) {
            guard end > start else { return }
            text += original.substring(with: NSRange(location: start, length: end - start))
            for hole in holes where hole.location >= start && hole.location < end {
                self.holes.append(NSRange(location: offset + hole.location - start, length: hole.length))
            }
            offset += end - start
        }
        func append(_ separator: String) {
            text += separator
            offset += separator.utf16.count
        }
        let hebrew = ReadrPDFPageText.needsOrdering(source)
        guard let first = native.first, hebrew, verified, !(interleaved && unplaced) else {
            // Even when ranges overlap too much to reorder, consecutive
            // glyphs on distinct physical rows cannot form a single word.
            var start = 0
            for g in glyphs {
                let id = ids[g.range.location] ?? (line: 0, column: 0)
                if hebrew, let prior = entries.last, prior.line != id.line,
                   breaks.contains(g.range.location) {
                    copy(start, g.range.location)
                    append("\n")
                    start = g.range.location
                }
                let logical = NSRange(location: g.range.location + offset - start, length: g.range.length)
                entries.append(Entry(glyph: g, logical: logical, line: id.line, column: id.column))
            }
            copy(start, original.length)
            sectionBreaks = zip(entries, entries.dropFirst()).compactMap { a, b in
                a.column == b.column ? nil : b.logical.location
            }
            return
        }

        // Shared physical columns have already passed the independent gutter
        // checks. Preserve the producer's order *within* each column.
        // A completely unreadable row between columns has no defensible
        // destination. Keep native row order but still repair verified runs.
        let ordered = unplaced ? native : native.sorted {
            if $0.column != $1.column { return $0.column < $1.column }
            // Only overlapping rows require physical order within a column.
            let a = region[$0.id, default: 0], b = region[$1.id, default: 0]
            return a == b ? $0.id < $1.id : a < b
        }
        let nativeIndices = Dictionary(uniqueKeysWithValues: native.enumerated().map { ($1.id, $0) })
        var furthest = -1
        let boxes = Dictionary(uniqueKeysWithValues: lines.map { ($0.id, $0.box) })
        func aligned(_ line: Line) -> Bool {
            guard let box = boxes[line.id], line.words.count >= 3 else { return false }
            return lines.contains { other in
                guard other.column == line.column, other.id != line.id,
                      other.words.count >= 3, let neighbour = boxes[other.id] else { return false }
                let tolerance = min(box.height, neighbour.height) * 0.2
                return abs(neighbour.minX - box.minX) < tolerance && abs(neighbour.maxX - box.maxX) < tolerance
            }
        }
        let spacing = ReadrPDFJustifiedSpacing(lines.map { $0.damaged || $0.reversed ? [] : $0.native })
        copy(0, first.range.location)
        for (index, line) in ordered.enumerated() {
            let position = nativeIndices[line.id] ?? index
            if index > 0 {
                // Keep a separator with neighbours that move together, or
                // at an intact boundary before/after a reordered region.
                let together = nativeIndices[ordered[index - 1].id] == position - 1
                let cut = together ? position : index
                let start = ends[cut - 1], end = native[cut].range.location
                // Newly adjacent rows never inherit another pair's empty gap.
                let separate = start == end && (!together || breaks.contains(end))
                if separate || start > end || (!together && furthest >= index) {
                    append(ordered[index - 1].column == line.column ? "\n" : "\u{2029}")
                } else if end == start + 1 && original.character(at: start) == 32
                            && line.reversed && ordered[index - 1].reversed {
                    append("\n")
                } else {
                    copy(start, end)
                }
            }
            furthest = max(furthest, position)
            if index > 0 && ordered[index - 1].column != line.column { sectionBreaks.append(offset) }
            func emit(_ glyph: Glyph) {
                let logical = NSRange(location: offset, length: glyph.range.length)
                entries.append(Entry(glyph: glyph, logical: logical, line: line.id, column: line.column))
                append(glyph.text)
            }
            let inferred = line.inferredSpaces(aligned: aligned(line))
            if line.reversed {
                for (separator, glyph) in line.reordered(original, inferred: inferred) {
                    append(separator)
                    emit(glyph)
                }
                continue
            }
            // Retain the literal native gaps. A newline inside a physical
            // baseline or repeated justification across rows is independent
            // evidence for a missing word separator.
            let absorbed = line.damaged ? [] : spacing.starts(in: line.native, id: line.id)
            let starts = Set(line.words.compactMap { $0.first?.range.location })
            if let first = line.native.first { copy(line.range.location, first.range.location) }
            var previous: Glyph?
            for glyph in line.native {
                if let prior = previous {
                    let start = NSMaxRange(prior.range), end = glyph.range.location
                    let gap = original.substring(with: NSRange(location: start, length: end - start))
                    // Once columns are fixed, retain the native separator
                    // across a local margin, regardless of the label's text.
                    let a = prior.bounds, b = glyph.bounds
                    let localGap = max(a.minX - b.maxX, b.minX - a.maxX)
                    let falseBreak = gap.count == 1 && gap.first?.isNewline == true
                        && localGap < min(a.height, b.height)
                    if !line.damaged && ((starts.contains(end) && falseBreak)
                        || (gap.isEmpty && (inferred.contains(end) || absorbed.contains(end)))) {
                        append(" ")
                    } else {
                        copy(start, end)
                    }
                }
                emit(glyph)
                previous = glyph
            }
            if let previous { copy(NSMaxRange(previous.range), NSMaxRange(line.range)) }
        }
        copy(previousEnd, original.length)
    }
}
