import Foundation

/// Only the read closure can touch the mounted PDF. The document loop,
/// normalization, snippets, and index digest run on this worker's executor.
actor ReadrPDFPageScan {
    func reduce<Value: Sendable, Page: Sendable>(
        count: Int, into initial: Value,
        read: @MainActor @Sendable (Int) async throws -> Page,
        consume: @Sendable (inout Value, Int, Page) throws -> Void
    ) async throws -> Value {
        var result = initial
        for index in 0..<count {
            try Task.checkCancellation()
            let page = try await read(index)
            try Task.checkCancellation()
            try consume(&result, index, page)
        }
        try Task.checkCancellation()
        return result
    }

    func drag(_ model: ReadrPDFPageText, previous: [NSRange], current: [NSRange], point: CGPoint,
              end: CGPoint, tolerance: CGFloat) -> ReadrPDFTextSpan? {
        // Proximity alone cannot distinguish a new drag from a handle.
        // The live selection must have changed around the same fixed edge.
        func restorable(_ span: ReadrPDFTextSpan) -> Bool {
            model.canVerifyDrag(span) && model.span(rectangles: span.rectangles, quote: span.text)?.range == span.range
        }
        let mapped = model.savedRanges(forNativeRanges: current)
        if previous != current,
           let fixed = model.stationaryEndpoint(nativeRanges: previous, near: point, tolerance: tolerance),
           let position = model.offset(at: fixed),
           let selected = model.selection(from: fixed, to: end),
           let lower = mapped.map(\.location).min(), let upper = mapped.map({ NSMaxRange($0) }).max(),
           let edge = model.entries.first(where: { $0.logical.location == position }),
           (lower == position && selected.range.location == lower)
            || (upper == NSMaxRange(edge.logical) && NSMaxRange(selected.range) == upper) {
            return restorable(selected) ? selected : nil
        }
        guard let selected = model.selection(from: point, to: end), restorable(selected) else { return nil }
        return selected
    }

    func assemble(source: String, glyphs: [ReadrPDFGlyph]) -> ReadrPDFPageText {
        ReadrPDFPageText(source: source, glyphs: glyphs)
    }
}

/// Costs include the payload and a conservative allowance for storage overhead.
/// A page larger than the budget is returned to its caller without being cached.
struct ReadrPDFByteCache<Key: Hashable, Value> {
    let limit: Int
    private(set) var used = 0
    private var clock: UInt64 = 0
    private var items: [Key: (value: Value, cost: Int, time: UInt64)] = [:]

    init(limit: Int) { self.limit = max(0, limit) }

    mutating func value(for key: Key) -> Value? {
        clock &+= 1
        items[key]?.time = clock
        return items[key]?.value
    }

    mutating func insert(_ value: Value, key: Key, bytes: Int) {
        used -= items.removeValue(forKey: key)?.cost ?? 0
        guard bytes > 0, bytes <= limit else { return }
        while used > limit - bytes, let oldest = items.min(by: { $0.value.time < $1.value.time }) {
            used -= oldest.value.cost
            items.removeValue(forKey: oldest.key)
        }
        clock &+= 1
        items[key] = (value, bytes, clock)
        used += bytes
    }
}
