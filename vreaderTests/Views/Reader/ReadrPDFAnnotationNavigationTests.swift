#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
@testable import vreader

@Suite("Readr saved PDF annotation navigation preserves native geometry") @MainActor
struct ReadrPDFAnnotationNavigationTests {
    @Test func payloadPreservesTheOriginalSavedAnchorQuoteAndReaderScope() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.connection.disconnect(fixture.view) }
            let token = UUID()
            let note = Notification(name: .readerNavigateToLocator, object: fixture.record.locator,
                userInfo: ReadrPDFNavigationRequest.userInfo(annotation: fixture.record, readerToken: token))
            let target = try #require(ReadrPDFNavigationRequest.annotationTarget(from: note))
            #expect(target.anchor == fixture.record.anchor)
            #expect(target.expectedText == fixture.record.selectedText)
            #expect(target.pageIndex == fixture.record.locator.page)
            #expect(target.bookFingerprintKey == fixture.record.locator.bookFingerprint.canonicalKey)
            #expect(note.object as? Locator == fixture.record.locator)
            #expect(ReadrReaderEventTarget.accepts(note, readerToken: token))
            #expect(!ReadrReaderEventTarget.accepts(note, readerToken: UUID()))
        }
    }

    @Test func repeatedQuoteResolvesItsSavedSecondOccurrenceWithoutChangingTheUserSelection() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.connection.disconnect(fixture.view) }
            let target = try payload(fixture.record)
            let page = try #require(fixture.document.page(at: 0))
            let first = (try #require(page.string) as NSString).range(of: "needle")
            let nativeSelection = try #require(page.selection(for: first))
            fixture.view.setCurrentSelection(nativeSelection, animate: false)
            let hash = fixture.record.locator.canonicalHash
            let resolved = try #require(ReadrPDFAnnotationNavigation.textTarget(for: target,
                fingerprint: target.bookFingerprintKey, connection: fixture.connection))
            #expect(resolved.range.startUTF16 == fixture.range.location)
            #expect(resolved.range.endUTF16 == NSMaxRange(fixture.range))
            #expect(resolved.expectedText == "needle")
            #expect(fixture.record.locator.canonicalHash == hash)
            #expect(fixture.view.currentSelection?.range(at: 0, on: page) == first)
            let actual = try #require(ReadrPDFNavigationResolver.selection(for: resolved, in: fixture.connection))
            #expect(actual.range(at: 0, on: page) == fixture.range)
        }
    }

    @Test(arguments: [
        CGRect.zero, CGRect(x: -0.1, y: 0.1, width: 0.2, height: 0.2),
        CGRect(x: 0.9, y: 0.1, width: 0.2, height: 0.2),
        CGRect(x: 0.1, y: 0.9, width: 0.2, height: 0.2),
        CGRect(x: CGFloat.nan, y: 0.1, width: 0.2, height: 0.2),
        CGRect(x: 0.1, y: 0.1, width: CGFloat.infinity, height: 0.2),
        CGRect(x: 0.1, y: 0.1, width: -0.1, height: 0.2)
    ])
    func malformedSavedRectanglesCannotReachPDFKitOrGuessAQuote(rect: CGRect) async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.connection.disconnect(fixture.view) }
            let original = try payload(fixture.record)
            let target = ReadrPDFAnnotationTarget(bookFingerprintKey: original.bookFingerprintKey,
                pageIndex: 0, anchor: .pdf(page: 0, rects: [rect]), expectedText: "needle")
            #expect(ReadrPDFAnnotationNavigation.textTarget(for: target,
                fingerprint: original.bookFingerprintKey, connection: fixture.connection) == nil)
            #expect(fixture.view.currentSelection == nil)
        }
    }

    @Test func wrongBookPageQuoteAndBlankGeometryCannotResolve() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.connection.disconnect(fixture.view) }
            let original = try payload(fixture.record)
            let targets = [
                ReadrPDFAnnotationTarget(bookFingerprintKey: "different-book", pageIndex: 0,
                    anchor: original.anchor, expectedText: "needle"),
                ReadrPDFAnnotationTarget(bookFingerprintKey: original.bookFingerprintKey, pageIndex: Int.max,
                    anchor: .pdf(page: Int.max, rects: [CGRect(x: 0.1, y: 0.1, width: 0.1, height: 0.1)]), expectedText: "needle"),
                ReadrPDFAnnotationTarget(bookFingerprintKey: original.bookFingerprintKey, pageIndex: 0,
                    anchor: .pdf(page: 1, rects: [CGRect(x: 0.1, y: 0.1, width: 0.1, height: 0.1)]), expectedText: "needle"),
                ReadrPDFAnnotationTarget(bookFingerprintKey: original.bookFingerprintKey, pageIndex: 0,
                    anchor: original.anchor, expectedText: "a different quote"),
                ReadrPDFAnnotationTarget(bookFingerprintKey: original.bookFingerprintKey, pageIndex: 0,
                    anchor: .pdf(page: 0, rects: [CGRect(x: 0.8, y: 0.1, width: 0.1, height: 0.1)]), expectedText: "needle")
            ]
            for target in targets {
                #expect(ReadrPDFAnnotationNavigation.textTarget(for: target,
                    fingerprint: original.bookFingerprintKey, connection: fixture.connection) == nil)
            }
        }
    }

    @Test func aReplacedPageCannotReuseOldGeometryWhenItsExactQuoteChanged() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.connection.disconnect(fixture.view) }
            let old = try payload(fixture.record)
            let replacement = try ReadrPDFSelectionFixture.document(texts: ["replacement source has no matching word"])
            let newView = views.makeView(document: replacement)
            fixture.connection.connect(newView)
            defer { fixture.connection.disconnect(newView) }
            #expect(ReadrPDFAnnotationNavigation.textTarget(for: old,
                fingerprint: old.bookFingerprintKey, connection: fixture.connection) == nil)
        }
    }

    @Test func multiLineAnchorMustReproduceItsWholeQuoteBeforeUsingItsFirstNativeRange() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["First selected line.\nSecond selected line."])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let selection = try ReadrPDFSelectionFixture.selection(in: document, pages: [0])
            let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
            let event = try #require(snapshot.events.first)
            let target = ReadrPDFAnnotationTarget(bookFingerprintKey: "fixture", pageIndex: 0,
                anchor: event.anchor, expectedText: event.selectedText)
            let resolved = try #require(ReadrPDFAnnotationNavigation.textTarget(for: target,
                fingerprint: "fixture", connection: connection))
            let page = try #require(document.page(at: 0))
            #expect(resolved.range.startUTF16 == selection.range(at: 0, on: page).location)
            #expect(ReadrPDFNavigationResolver.selection(for: resolved, in: connection) != nil)
            let wrong = ReadrPDFAnnotationTarget(bookFingerprintKey: "fixture", pageIndex: 0,
                anchor: event.anchor, expectedText: "First selected line.")
            #expect(ReadrPDFAnnotationNavigation.textTarget(for: wrong,
                fingerprint: "fixture", connection: connection) == nil)
        }
    }

    @Test(arguments: [false, true])
    func inaccessibleSelectionCannotBeReconstructedFromSavedGeometry(locked: Bool) async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.connection.disconnect(fixture.view) }
            let target = try payload(fixture.record)
            let data = try #require(fixture.document.dataRepresentation(options: [
                PDFDocumentWriteOption.userPasswordOption: "fixture-user",
                PDFDocumentWriteOption.ownerPasswordOption: "fixture-owner",
                PDFDocumentWriteOption.accessPermissionsOption: NSNumber(
                    value: PDFAccessPermissions.allowsContentAccessibility.rawValue)
            ]))
            let restricted = try #require(PDFDocument(data: data))
            if !locked { #expect(restricted.unlock(withPassword: "fixture-user")) }
            #expect(restricted.isLocked == locked)
            #expect(!restricted.allowsCopying)
            let restrictedView = views.makeView(document: restricted)
            fixture.connection.connect(restrictedView)
            defer { fixture.connection.disconnect(restrictedView) }
            #expect(ReadrPDFAnnotationNavigation.textTarget(for: target,
                fingerprint: target.bookFingerprintKey, connection: fixture.connection) == nil)
        }
    }

    @Test func legacyRecordDoesNotManufactureAnAnchorAndKeepsAmbiguity() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.connection.disconnect(fixture.view) }
            let record = fixture.record
            let legacy = HighlightRecord(highlightId: record.highlightId, locator: record.locator, anchor: nil,
                profileKey: record.profileKey, selectedText: record.selectedText, color: record.color,
                note: record.note, createdAt: record.createdAt, updatedAt: record.updatedAt)
            let token = UUID()
            let request = Notification(name: .readerNavigateToLocator, object: legacy.locator,
                userInfo: ReadrPDFNavigationRequest.userInfo(annotation: legacy, readerToken: token))
            #expect(ReadrPDFNavigationRequest.annotationTarget(from: request) == nil)
            #expect(ReadrPDFNavigationRequest.textTarget(from: request) == nil)
            #expect(ReadrReaderEventTarget.accepts(request, readerToken: token))
            let sourceText = try #require(fixture.document.page(at: 0)?.string)
            #expect(ReadrPDFQuoteResolver.uniqueRange(of: "needle", in: sourceText) == nil)
        }
    }

    private func payload(_ record: HighlightRecord) throws -> ReadrPDFAnnotationTarget {
        try #require(ReadrPDFNavigationRequest.annotationTarget(from: Notification(
            name: .readerNavigateToLocator, object: record.locator,
            userInfo: ReadrPDFNavigationRequest.userInfo(annotation: record, readerToken: UUID()))))
    }

    private func makeFixture(views: PDFKitTestViewScope) throws -> (document: PDFDocument, view: PDFView,
        connection: ReadrPDFViewConnection, record: HighlightRecord, range: NSRange) {
        let document = try ReadrPDFSelectionFixture.document(texts: ["needle first needle second"])
        let view = views.makeView(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
        let range = (source.text as NSString).range(of: "needle", options: .backwards)
        let textTarget = try #require(source.target(for: range))
        let selection = try #require(ReadrPDFNavigationResolver.selection(for: textTarget, in: connection))
        let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(selection: selection, in: view))
        let event = try #require(snapshot.events.first)
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "4", count: 64),
                                              fileByteCount: 100, format: .pdf)
        let locator = try #require(LocatorFactory.pdf(fingerprint: fingerprint, page: 0, textQuote: "needle"))
        let record = HighlightRecord(highlightId: UUID(), locator: locator, anchor: event.anchor,
            profileKey: "saved", selectedText: "needle", color: "green", note: "Saved exact occurrence",
            createdAt: .distantPast, updatedAt: .distantPast)
        return (document, view, connection, record, range)
    }
}
#endif
