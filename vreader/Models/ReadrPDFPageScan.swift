import Foundation

/// Only the read closure can touch the mounted PDF. The document loop,
/// normalization, snippets, and index digest run on this worker's executor.
actor ReadrPDFPageScan {
    func reduce<Value: Sendable>(
        count: Int, into initial: Value,
        read: @MainActor @Sendable (Int) async throws -> String,
        consume: @Sendable (inout Value, Int, String) throws -> Void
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

    func assemble(source: String, glyphs: [ReadrPDFGlyph]) -> ReadrPDFPageText {
        ReadrPDFPageText(source: source, glyphs: glyphs)
    }
}
