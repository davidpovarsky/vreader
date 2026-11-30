// Deterministic TextKit fixture: varying paragraph lengths and mixed Unicode
// are needed to pin an exact offset while width/font pagination changes.
#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr native text source restoration")
@MainActor
struct ReadrNativeTextRestoreTests {
    @Test func repaginationKeepsTheActualSourceOffset() throws {
        let text = (0..<160).map { index in
            let count = index < 70 ? 2 : 13
            return "\(index) " + String(repeating: "שלום 🌍 e\u{301} paragraph ", count: count)
        }.joined(separator: "\n")
        let target = (text as NSString).range(of: "81 ").location + 7
        #expect(target != NSNotFound)
        let navigator = NativeTextPageNavigator()
        navigator.paginate(text: text, font: .systemFont(ofSize: 17),
            viewportSize: CGSize(width: 680, height: 580))
        navigator.jumpToOffset(utf16Offset: target)

        navigator.paginate(text: text, font: .systemFont(ofSize: 25),
            viewportSize: CGSize(width: 310, height: 420))
        let narrow = try #require(navigator.currentPageCharRange)
        #expect(NSLocationInRange(target, narrow),
            "Repagination must retain the source offset, including the second column's anchor")

        navigator.paginate(text: text, font: .systemFont(ofSize: 17),
            viewportSize: CGSize(width: 680, height: 580))
        let restored = try #require(navigator.currentPageCharRange)
        #expect(NSLocationInRange(target, restored),
            "Repeated width/font changes must not replace the source anchor with page progression")
    }
}
#endif
