#if canImport(UIKit)
import Foundation
import ReadiumShared
import Testing
@testable import vreader

@Suite("Readr native Readium narration location")
struct ReadrReadiumNarrationLocatorTests {
    @Test func publicNativeQuoteAndContextSurviveLegacyEnvelopeProjection() throws {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "d", count: 64), fileByteCount: 100, format: .epub)
        let href = try #require(RelativeURL(path: "OPS/chapter.xhtml"))
        let native = ReadiumShared.Locator(href: href, mediaType: .xhtml,
            locations: .init(progression: 0.4), text: .init(after: " After.", before: "Before. ", highlight: "שָׁלוֹם 🌍."))
        let envelope = try #require(ReadiumEPUBReaderViewModel.makeVReaderLocator(from: native,
            fingerprintKey: fingerprint.canonicalKey, fingerprint: fingerprint, originalFormat: .epub))
        #expect(envelope.legacyLocator?.textQuote == native.text.highlight)
        #expect(envelope.legacyLocator?.textContextBefore == native.text.before)
        #expect(envelope.legacyLocator?.textContextAfter == native.text.after)
        #expect(envelope.legacyLocator?.charOffsetUTF16 == nil)
    }
}
#endif
