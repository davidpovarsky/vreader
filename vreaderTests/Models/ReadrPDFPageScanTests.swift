import Foundation
import Testing
@testable import vreader

@Suite("Live PDF scan scheduling")
@MainActor
struct ReadrPDFPageScanTests {
    @Test func backgroundProcessingKeepsPageNumbersAndMainActorResponsive() async throws {
        let scan = ReadrPDFPageScan()
        var visited = 0
        let pages = try await scan.reduce(count: 691, into: [Int](), read: { index in
            MainActor.assertIsolated()
            visited += 1
            return index == 22 ? "" : "דברי"
        }, consume: { result, index, text in
            #expect(!Thread.isMainThread)
            if !text.isEmpty { result.append(index) }
        })
        #expect(visited == 691)
        #expect(pages == Array(0..<691).filter { $0 != 22 })
    }

    @Test func invalidationDiscardsThePartialScan() async throws {
        var visited = 0
        do {
            _ = try await ReadrPDFPageScan().reduce(count: 691, into: 0, read: { index in
                visited += 1
                if index == 7 { throw CancellationError() }
                return "page"
            }, consume: { count, _, _ in count += 1 })
            Issue.record("Published partial text after disconnect")
        } catch is CancellationError {
            #expect(visited == 8)
        }
    }
}

extension ReadrPDFPageScanTests {
    @Test func byteBudgetEvictsLeastRecentlyUsedAndRejectsOversize() {
        var cache = ReadrPDFByteCache<Int, String>(limit: 12)
        cache.insert("A", key: 1, bytes: 5)
        cache.insert("B", key: 2, bytes: 6)
        #expect(cache.value(for: 1) == "A")
        cache.insert("C", key: 3, bytes: 7)
        #expect(cache.value(for: 2) == nil)
        #expect(cache.used == 12)
        cache.insert("D", key: 1, bytes: 13)
        #expect(cache.value(for: 1) == nil)
        #expect(cache.value(for: 3) == "C")
        #expect(cache.used == 7)
    }
}
