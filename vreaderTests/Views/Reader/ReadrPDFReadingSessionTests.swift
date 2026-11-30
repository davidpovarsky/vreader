#if canImport(UIKit)
import Foundation
import UIKit
import Testing
@testable import vreader

@Suite("Readr PDF reading session retains page identity and source anchors")
@MainActor
struct ReadrPDFReadingSessionTests {
    @Test func scrollAndPagedTurnsRetainImagePagesAndClampAtDocumentBoundaries() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["first", "", "last"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFReadingSession()
        #expect(session.activate(connection: connection, fingerprint: UUID().uuidString, pageIndex: 0, allowResume: false))
        #expect(!session.turn(forward: false, layout: .scroll))
        #expect(session.turn(forward: true, layout: .scroll))
        #expect(session.source?.pageIndex == 1)
        #expect(session.source?.hasReadableText == false)
        #expect(session.turn(forward: true, layout: .paged))
        #expect(session.source?.pageIndex == 2)
        #expect(!session.turn(forward: true, layout: .scroll))
        #expect(session.turn(forward: false, layout: .scroll))
        #expect(session.source?.pageIndex == 1)
        #expect(view.document === document)
        session.invalidate()
    }

    @Test func repaginationKeepsTheExactOffsetAndObsoletePageScrollCallbacksAreRejected() throws {
        let text = String(repeating: "Long paragraph with exact source anchors. ", count: 180)
        let document = try ReadrPDFSelectionFixture.document(texts: [text, "next page"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFReadingSession()
        #expect(session.activate(connection: connection, fingerprint: UUID().uuidString, pageIndex: 0, allowResume: false))
        let source = try #require(session.source)
        let offset = min(80, source.lengthUTF16)
        session.updateOffset(offset, sourceID: source.id)
        let attributed = TXTAttributedStringBuilder.build(text: source.text, config: TXTViewConfig())
        session.repaginate(attributedText: attributed, viewportSize: CGSize(width: 180, height: 160),
            columns: 2, sourceID: source.id)
        #expect(session.offsetUTF16 == offset)
        session.repaginate(attributedText: attributed, viewportSize: CGSize(width: 300, height: 280),
            columns: 1, sourceID: source.id)
        #expect(session.offsetUTF16 == offset)
        #expect(session.navigator.currentAnchorUTF16 == offset)
        #expect(session.moveToPage(1, offsetUTF16: 0))
        session.updateOffset(offset, sourceID: source.id)
        #expect(session.offsetUTF16 == 0)
        session.invalidate()
    }

    @Test func exactSearchAndReopenUseOnlyMatchingPageSourceWhileCanonicalPageWins() throws {
        let defaults = try #require(UserDefaults(suiteName: "ReadrPDFSession-\(UUID())"))
        let store = ReadrPDFSourceResumeStore(defaults: defaults)
        let fingerprint = UUID().uuidString
        let document = try ReadrPDFSelectionFixture.document(texts: ["needle one needle two", "another page"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFReadingSession(resumeStore: store)
        #expect(session.activate(connection: connection, fingerprint: fingerprint, pageIndex: 0, allowResume: false))
        let source = try #require(session.source)
        let range = (source.text as NSString).range(of: "needle", options: .backwards)
        #expect(session.navigate(to: try #require(source.target(for: range))))
        #expect(session.offsetUTF16 == range.location)
        #expect(session.searchRange == range)
        session.invalidate()
        let reopened = ReadrPDFReadingSession(resumeStore: store)
        #expect(reopened.activate(connection: connection, fingerprint: fingerprint, pageIndex: 0, allowResume: true))
        #expect(reopened.offsetUTF16 == range.location)
        reopened.invalidate()
        let changedCanonical = ReadrPDFReadingSession(resumeStore: store)
        #expect(changedCanonical.activate(connection: connection, fingerprint: fingerprint, pageIndex: 1, allowResume: true))
        #expect(changedCanonical.source?.pageIndex == 1)
        #expect(changedCanonical.offsetUTF16 == 0)
        changedCanonical.invalidate()
        store.remove(fingerprint: fingerprint)
    }

    @Test func reopeningInReadingViewDoesNotReturnToTheNativeViewsInitialPage() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["native initial page", "saved canonical page"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFReadingSession()
        #expect(document.index(for: try #require(view.currentPage)) == 0)
        #expect(session.activate(connection: connection, fingerprint: UUID().uuidString,
            pageIndex: 1, allowResume: true))
        session.deactivate()
        #expect(document.index(for: try #require(view.currentPage)) == 1)
        #expect(view.document === document)
        session.invalidate()
    }

    @Test func outlineWithoutIntersectingGlyphRetainsItsNativePageAndZoomOnReturn() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["first page", "outline page"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let session = ReadrPDFReadingSession()
        #expect(session.activate(connection: connection, fingerprint: UUID().uuidString,
            pageIndex: 0, allowResume: false))
        let target = ReadrPDFDestinationTarget(documentIdentity: try #require(connection.documentIdentity),
            pageIndex: 1, point: CGPoint(x: 8, y: 8), zoom: 1.75)
        #expect(session.navigate(to: target))
        #expect(session.source?.pageIndex == 1)
        #expect(session.offsetUTF16 == 0)
        #expect(session.status != nil)
        session.deactivate()
        #expect(document.index(for: try #require(view.currentPage)) == 1)
        #expect(abs(view.scaleFactor - 1.75) < 0.001)
        #expect(view.document === document)
        session.invalidate()
    }

    @Test func cachedPageTextIsRevalidatedWhenTheSameLiveDocumentChanges() throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["old source", "second page"])
        let replacement = try ReadrPDFSelectionFixture.document(texts: ["replacement source"])
        let view = ReadrPDFSelectionFixture.view(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let identity = connection.documentIdentity
        let session = ReadrPDFReadingSession()
        #expect(session.activate(connection: connection, fingerprint: UUID().uuidString,
            pageIndex: 0, allowResume: false))
        let oldID = try #require(session.source?.id)
        #expect(session.moveToPage(1, offsetUTF16: 0))
        document.removePage(at: 0)
        document.insert(try #require(replacement.page(at: 0)), at: 0)
        #expect(session.moveToPage(0, offsetUTF16: 0))
        #expect(session.source?.text.contains("replacement source") == true)
        #expect(session.source?.id != oldID)
        #expect(connection.documentIdentity == identity)
        session.invalidate()
    }
}
#endif
