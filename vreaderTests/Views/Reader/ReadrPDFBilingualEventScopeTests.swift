#if canImport(UIKit)
import Foundation
import Testing
@testable import vreader

@Suite("PDF bilingual commands stay with their reader and book")
struct ReadrPDFBilingualEventScopeTests {
    @Test func matchingReaderAndFingerprintAreBothRequired() {
        let token = UUID()
        let accepted = Notification(name: .readerMoreBilingual, object: nil,
            userInfo: ["readerToken": token, "fingerprintKey": "book-a"])
        #expect(ReadrPDFBilingualEventTarget.accepts(accepted, readerToken: token, fingerprintKey: "book-a"))
        #expect(!ReadrPDFBilingualEventTarget.accepts(accepted, readerToken: UUID(), fingerprintKey: "book-a"))
        #expect(!ReadrPDFBilingualEventTarget.accepts(accepted, readerToken: token, fingerprintKey: "book-b"))
        #expect(!ReadrPDFBilingualEventTarget.accepts(
            Notification(name: .readerBilingualRetry, object: nil), readerToken: token, fingerprintKey: "book-a"))
    }

    @Test func payloadRetainsBothIdentifiersForRetryAndTranslate() {
        let token = UUID()
        let info = ReadrPDFBilingualEventTarget.userInfo(readerToken: token, fingerprintKey: "book-a")
        #expect(info["readerToken"] as? UUID == token)
        #expect(info["fingerprintKey"] as? String == "book-a")
        let legacy = ReadrPDFBilingualEventTarget.userInfo(readerToken: nil, fingerprintKey: "book-a")
        #expect(legacy["readerToken"] == nil)
        #expect(ReadrPDFBilingualEventTarget.accepts(
            Notification(name: .readerOpenAITranslate, object: nil, userInfo: legacy),
            readerToken: nil, fingerprintKey: "book-a"))
    }
}
#endif
