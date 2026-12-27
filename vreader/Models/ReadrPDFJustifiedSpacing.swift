import Foundation

/// Some PDFKit selections meet exactly halfway across a missing space.
/// Learn advances from other, explicitly spaced lines on this page. Both
/// neighbours must fit the same half-space, including on compressed lines.
struct ReadrPDFJustifiedSpacing {
    typealias Glyph = ReadrPDFGlyph

    // An advance cannot turn a mark or a joining sign into a word break.
    static func allowsBreak(after a: Glyph, before b: Glyph) -> Bool {
        func protected(_ glyph: Glyph) -> Bool {
            glyph.text.unicodeScalars.contains {
                $0.properties.generalCategory == .nonspacingMark || "״׳־".unicodeScalars.contains($0)
            }
        }
        return !protected(a) && !protected(b) && !b.text.contains(where: { "ךםןףץ".contains($0) })
    }

    private struct Sample {
        let id: Int
        let box: CGRect
        let halfSpace: CGFloat
        let glyphs: [Glyph]
    }

    private let samples: [Sample]

    init(_ rows: [[Glyph]]) {
        samples = rows.enumerated().compactMap { id, row in
            let gaps = zip(row, row.dropFirst()).compactMap { a, b -> CGFloat? in
                guard NSMaxRange(a.range) < b.range.location else { return nil }
                return a.bounds.minX - b.bounds.maxX
            }
            guard gaps.count >= 3, let first = row.first, let minGap = gaps.min(), let maxGap = gaps.max(),
                  minGap > 0, maxGap - minGap < first.bounds.height * 0.003 else { return nil }
            // Punctuation is often glued to the next word, inflating that
            // word's first box. Don't use it to calibrate a normal letter.
            let glyphs = row.indices.compactMap { i -> Glyph? in
                if i > 0, row[i - 1].text.allSatisfy(\.isPunctuation),
                   NSMaxRange(row[i - 1].range) == row[i].range.location { return nil }
                return row[i]
            }
            return Sample(id: id, box: row.reduce(.null) { $0.union($1.bounds) },
                          halfSpace: gaps.reduce(0, +) / CGFloat(2 * gaps.count), glyphs: glyphs)
        }
    }

    func starts(in row: [Glyph], id: Int) -> Set<Int> {
        guard samples.count >= 3, row.count >= 4, let first = row.first, let last = row.last,
              row.allSatisfy({ $0.text.allSatisfy(\.isPunctuation) || ReadrPDFPageText.needsOrdering($0.text) })
        else { return [] }
        let height = first.bounds.height
        let width = first.bounds.maxX - last.bounds.minX
        let controls = samples.filter { $0.id != id && abs($0.box.width - width) < height }
        guard controls.count >= 2 else { return [] }
        let measured = samples.first { $0.id == id }?.halfSpace
        if measured == nil {
            guard NSMaxRange(last.range) - first.range.location == row.reduce(0, { $0 + $1.range.length }),
                  zip(row, row.dropFirst()).allSatisfy({ abs($0.bounds.minX - $1.bounds.maxX) < height * 0.001 })
            else { return [] }
        }

        // Work in fractions of the selection height so zoom and font size
        // don't change the tolerance for PDF rounding.
        let unit = height / 2000
        func key(_ g: Glyph) -> String { g.text.allSatisfy(\.isPunctuation) ? "." : g.text }
        var widths = [String: Set<CGFloat>]()
        for sample in controls {
            for g in sample.glyphs where abs(g.bounds.height - height) < unit {
                widths[key(g), default: []].insert(g.bounds.width)
            }
        }
        let shifts = row.map { glyph in
            (widths[key(glyph)] ?? []).map { (glyph.bounds.width - $0) / unit }
        }
        let unusual = shifts.map { !$0.contains(where: { abs($0) <= 2 }) }
        // A change to the font or tracking widens interiors too. Require
        // at least half the row to agree with unmodified letter advances.
        guard unusual.filter({ $0 }).count * 2 <= row.count else { return [] }
        let shift: CGFloat
        if let measured {
            guard measured >= 10 * unit else { return [] }
            shift = measured / unit
        } else {
            guard let common = commonShift(shifts, unusual: unusual) else { return [] }
            shift = common
        }

        let shifted = shifts.map { values in values.contains { abs($0 - shift) <= 2 } }

        // A normal part of the line says nothing about a tracked word
        // elsewhere. Check both populations within each native token.
        var eligible = [Int]()
        var start = 0
        for end in 1...row.count where end == row.count || NSMaxRange(row[end - 1].range) != row[end].range.location {
            defer { start = end }
            guard end - start >= 4, !unusual[start], !unusual[end - 1],
                  unusual[start..<end].filter({ $0 }).count * 2 <= end - start else { continue }
            for i in (start + 2)..<(end - 1) {
                let a = row[i - 1], b = row[i]
                guard Self.allowsBreak(after: a, before: b), b.text.contains(where: \.isLetter),
                      shifted[i - 1], shifted[i], abs(a.bounds.minX - b.bounds.maxX) < unit else { continue }
                // An isolated widened pair inside a spaced line is ambiguous
                // without an independent word ending and normal surrounding ink.
                if measured != nil {
                    let wordEnd = a.text.unicodeScalars.contains {
                        $0.properties.isTerminalPunctuation || "ךםןףץ".unicodeScalars.contains($0)
                    }
                    guard wordEnd, !(unusual[i - 2] && shifted[i - 2]),
                          !(unusual[i + 1] && shifted[i + 1]) else { continue }
                }
                eligible.append(i)
            }
        }

        // A masked glyph can match more than one normal advance. Prefer
        // pairs that explain two unusual widths and never reuse a box.
        var chosen = Set<Int>()
        for score in [2, 1] {
            for i in eligible {
                guard (unusual[i - 1] ? 1 : 0) + (unusual[i] ? 1 : 0) == score,
                      !chosen.contains(i - 1), !chosen.contains(i + 1) else { continue }
                chosen.insert(i)
            }
        }
        if measured == nil {
            // One stretch of tracking can contain many adjacent pairs.
            // Require several independent changes back to ordinary advances.
            let groups = chosen.filter { !chosen.contains($0 - 2) }
            guard chosen.count >= 4, groups.count >= 3 else { return [] }
        }
        return Set(chosen.map { row[$0].range.location })
    }

    // Without visible spaces require a unique repeated adjustment, supported
    // by independent boxes. Each glyph gets at most one vote per candidate.
    private func commonShift(_ shifts: [[CGFloat]], unusual: [Bool]) -> CGFloat? {
        var votes = [Int: Int]()
        for i in shifts.indices where unusual[i] {
            var candidates = Set<Int>()
            for value in shifts[i] where abs(value) >= 10 && abs(value) < 200 {
                let center = Int(value.rounded())
                candidates.formUnion((center - 1)...(center + 1))
            }
            for candidate in candidates { votes[candidate, default: 0] += 1 }
        }
        guard let best = votes.values.max(), best >= 6 else { return nil }
        let peaks = votes.keys.filter { votes[$0] == best }.sorted()
        guard let first = peaks.first, let last = peaks.last, last - first <= 2 else { return nil }
        return CGFloat(peaks[peaks.count / 2])
    }
}
