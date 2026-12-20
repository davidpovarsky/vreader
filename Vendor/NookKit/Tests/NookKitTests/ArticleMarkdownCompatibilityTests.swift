import Foundation
import XCTest
@testable import NookKit

final class ArticleMarkdownCompatibilityTests: XCTestCase {
    func testNativeBlocksPreserveHeadingAndRelativeLink() throws {
        let input = "# ספר\n\n[Source](chapter)"
        let base = try XCTUnwrap(URL(string: "https://example.org/book/"))
        let blocks = try XCTUnwrap(MarkdownNativeParser.blocks(
            from: input, baseURL: base, protectedBlocks: [:]
        ))
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks.first, .heading(level: 1, html: "ספר"))
        guard case let .text(html) = blocks.last else {
            return XCTFail("Missing article paragraph")
        }
        XCTAssertTrue(html.contains("https://example.org/book/chapter"))
        XCTAssertTrue(html.contains("Source"))
    }

    @MainActor
    func testStreamingMarkdownRetainsTextAndHidesIncompleteLink() {
        let output = StreamingMarkdownFormatter.attributed(
            "**ספר** [Source](https://example.org/book", baseSize: 16
        )
        XCTAssertEqual(String(output.characters), "ספר Source")
    }
}
