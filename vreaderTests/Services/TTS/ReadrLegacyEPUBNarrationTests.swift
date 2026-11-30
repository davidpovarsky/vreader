#if canImport(UIKit)
import Foundation
import Testing
@testable import vreader

@Suite("Readr legacy EPUB live narration")
@MainActor
struct ReadrLegacyEPUBNarrationTests {
    @Test func usesAlreadyOpenParserAndPreservesRemainingSpineOrder() async throws {
        let parser = MockEPUBParser()
        await parser.forceOpen()
        await parser.setSpineContent(["one.xhtml": "<p>Earlier.</p>",
            "two.xhtml": "<p>Current 🌍.</p><p>Next sentence.</p>", "three.xhtml": "<p>Last.</p>"])
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "c", count: 64), fileByteCount: 100, format: .epub)
        let items = ["one.xhtml", "two.xhtml", "three.xhtml"].enumerated().map {
            EPUBSpineItem(id: "\($0.offset)", href: $0.element, title: "Chapter \($0.offset + 1)", index: $0.offset)
        }
        let locator = try #require(Locator.validated(bookFingerprint: fingerprint, href: "two.xhtml", progression: 0.4))
        let provider = ReadrLegacyEPUBDocumentProvider(fingerprint: fingerprint, parser: parser, spineItems: items,
            currentLocator: { locator })
        let plan = try await ReadrNarrationSourceBuilder.build(provider: provider, title: "Legacy book", toc: [])
        #expect(await parser.openCallCount == 0)
        #expect(await parser.closeCallCount == 0)
        #expect(plan.context.navigationSpans.map(\.locator.href) == ["two.xhtml", "three.xhtml"])
        #expect(plan.context.documentOffsetUTF16 == nil)
        #expect(plan.context.positionNotice != nil)
        #expect(!plan.text.contains("Earlier"))
        #expect(plan.text.contains("Current 🌍."))
        let cursor = ReadrNarrationCursor(text: plan.text, context: plan.context)
        let navigation = try #require(cursor.navigationLocator(at: plan.fromOffset))
        #expect(navigation.href == "two.xhtml")
        #expect(navigation.textQuote == nil)
        #expect(navigation.charOffsetUTF16 == nil)
        provider.detach()
        await #expect(throws: ReadrNarrationSourceError.documentUnavailable) { try await provider.chunks() }
        #expect(await parser.closeCallCount == 0, "The provider must not close the host-owned parser")
    }
}
#endif
