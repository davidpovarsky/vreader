#if canImport(UIKit)
import Foundation
import SwiftData
import Testing
@testable import vreader

@Suite("Readr annotation review retains full highlight anchors") @MainActor
struct ReadrHighlightNavigationHandoffTests {
    @Test func defaultHighlightRouteRetainsTheExistingLocatorCallback() throws {
        let fixture = try makeFixture()
        var locations: [Locator] = []
        let sheet = HighlightsSheet(bookFingerprintKey: fixture.record.locator.bookFingerprint.canonicalKey,
            modelContainer: fixture.container, theme: .paper,
            onNavigate: { locations.append($0) }, onDismiss: {})
        sheet.navigateHighlight(fixture.record)
        #expect(locations == [fixture.record.locator])
    }

    @Test func highlightJumpAndEditDeliverTheSameUnmodifiedSavedRecord() throws {
        let fixture = try makeFixture()
        var records: [HighlightRecord] = []
        var fallbackCount = 0
        var dismissals = 0
        let sheet = HighlightsSheet(bookFingerprintKey: fixture.record.locator.bookFingerprint.canonicalKey,
            modelContainer: fixture.container, theme: .paper,
            onNavigate: { _ in fallbackCount += 1 }, onDismiss: { dismissals += 1 },
            readerToken: UUID(), onNavigateHighlight: { records.append($0) })
        sheet.navigateHighlight(fixture.record)
        sheet.edit(.highlight(fixture.record))
        #expect(records == [fixture.record, fixture.record])
        #expect(fallbackCount == 0)
        #expect(dismissals == 1)
    }

    @Test func standaloneNoteKeepsItsOriginalLocatorRoute() throws {
        let fixture = try makeFixture()
        var locations: [Locator] = []
        var highlightCount = 0
        var dismissals = 0
        let note = AnnotationRecord(annotationId: UUID(), locator: fixture.record.locator,
            profileKey: "saved", content: "Standalone", createdAt: .distantPast, updatedAt: .distantPast)
        let sheet = HighlightsSheet(bookFingerprintKey: note.locator.bookFingerprint.canonicalKey,
            modelContainer: fixture.container, theme: .paper,
            onNavigate: { locations.append($0) }, onDismiss: { dismissals += 1 },
            onNavigateHighlight: { _ in highlightCount += 1 })
        sheet.edit(.standalone(note))
        #expect(locations == [note.locator])
        #expect(highlightCount == 0 && dismissals == 1)
    }

    @Test func libraryEditOverrideStillOwnsItsOwnPresentation() throws {
        let fixture = try makeFixture()
        var edited: [UUID] = []
        var navigated = false
        var dismissed = false
        let sheet = HighlightsSheet(bookFingerprintKey: fixture.record.locator.bookFingerprint.canonicalKey,
            modelContainer: fixture.container, theme: .paper,
            onNavigate: { _ in navigated = true }, onDismiss: { dismissed = true },
            onEdit: { edited.append($0.id) }, onNavigateHighlight: { _ in navigated = true })
        sheet.edit(.highlight(fixture.record))
        #expect(edited == [fixture.record.highlightId])
        #expect(!navigated && !dismissed)
    }

    private func makeFixture() throws -> (container: ModelContainer, record: HighlightRecord) {
        let container = try ModelContainer(for: Schema(SchemaV9.models),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "5", count: 64),
                                              fileByteCount: 100, format: .pdf)
        let locator = try #require(LocatorFactory.pdf(fingerprint: fingerprint, page: 3, textQuote: "needle"))
        let record = HighlightRecord(highlightId: UUID(), locator: locator,
            anchor: .pdf(page: 3, rects: [CGRect(x: 0.1, y: 0.2, width: 0.2, height: 0.05)]),
            profileKey: "saved", selectedText: "needle", color: "yellow", note: "Exact source geometry",
            createdAt: .distantPast, updatedAt: .distantPast)
        return (container, record)
    }
}
#endif
