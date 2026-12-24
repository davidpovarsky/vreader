#if canImport(UIKit)
import Foundation
import SwiftData
import Testing
@testable import vreader

@Suite("Readr PDF contents preserves native destinations and bookmark routes")
@MainActor
struct ReadrPDFContentsTests {
    @Test func filterRetainsNativePointAndPinsTheCurrentOutlineEntry() {
        let identity = UUID()
        let first = ReadrPDFOutlineItem(id: "0", title: "Café introduction", depth: 0,
            destination: ReadrPDFDestinationTarget(documentIdentity: identity, pageIndex: 0,
                point: CGPoint(x: 30, y: 600), zoom: 0))
        let current = ReadrPDFOutlineItem(id: "1/0", title: "שלום", depth: 1,
            destination: ReadrPDFDestinationTarget(documentIdentity: identity, pageIndex: 4,
                point: CGPoint(x: 44, y: 270), zoom: 1.5))
        let projection = ReadrPDFContentsProjection(items: [first, current], currentPage: 4, query: "cafe")
        #expect(projection.visible == [first])
        #expect(projection.current == current)
        #expect(projection.pinnedCurrent == current)
        #expect(projection.visible[0].destination == first.destination)
        let cleared = ReadrPDFContentsProjection(items: [first, current], currentPage: 4, query: " ")
        #expect(cleared.visible.count == 2)
        #expect(cleared.pinnedCurrent == nil)
    }

    @Test func bookmarksAreDisplayedInPageOrderWithoutRewritingTheirCanonicalLocators() throws {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "f", count: 64),
            fileByteCount: 100, format: .pdf)
        let laterLocator = try #require(LocatorFactory.pdf(fingerprint: fingerprint, page: 9, textQuote: "later"))
        let firstLocator = try #require(LocatorFactory.pdf(fingerprint: fingerprint, page: 1, textQuote: "first"))
        let records = [record(laterLocator), record(firstLocator)]
        let sorted = ReadrPDFContentsProjection.orderedBookmarks(records)
        #expect(sorted.map(\.locator) == [firstLocator, laterLocator])
        #expect(Set(sorted.map(\.bookmarkId)) == Set(records.map(\.bookmarkId)))
        #expect(sorted[0].profileKey == records[1].profileKey)
    }

    @Test func bookmarksInitialRouteAndMissingOutlineRemainDistinct() throws {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "f", count: 64),
            fileByteCount: 100, format: .pdf)
        let container = try ModelContainer(for: Schema(SchemaV6.models),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        var searches = 0
        var dismissals = 0
        let panel = ReadrPDFContentsPanel(connection: ReadrPDFViewConnection(), fingerprint: fingerprint,
            modelContainer: container, currentLocator: nil, theme: .paper, initialTab: .bookmarks, bookTitle: "Book",
            onNavigate: { _, _ in }, onDismiss: { dismissals += 1 }, onOpenSearch: { searches += 1 })
        #expect(panel.initialTab == .bookmarks)
        panel.openSearch()
        #expect(dismissals == 1)
        #expect(searches == 1)
        #expect(ReadrPDFContentsProjection(items: [], currentPage: nil, query: "x").current == nil)
    }

    private func record(_ locator: Locator) -> BookmarkRecord {
        BookmarkRecord(bookmarkId: UUID(), locator: locator,
            profileKey: "\(locator.bookFingerprint.canonicalKey):\(locator.canonicalHash)",
            title: nil, createdAt: .distantPast, updatedAt: .distantPast)
    }
}
#endif
