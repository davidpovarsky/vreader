#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
@testable import vreader

@Suite("Readr PDF live text respects identity, unlock and extraction permissions")
@MainActor
struct ReadrPDFLiveTextProviderTests {
    private let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "7", count: 64),
        fileByteCount: 1234, format: .pdf)

    @Test func lockedLiveSourceRecoversAfterActualUnlockWithoutReopeningTheFile() async throws {
        try await withAsyncPDFKitTestViews { views in
            let original = try ReadrPDFSelectionFixture.document(texts: ["first exact page", "", "third page"])
            let data = try #require(original.dataRepresentation(options: [
                PDFDocumentWriteOption.userPasswordOption: "fixture-user",
                PDFDocumentWriteOption.ownerPasswordOption: "fixture-owner"
            ]))
            let document = try #require(PDFDocument(data: data))
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let provider = ReadrPDFLiveChapterTextProvider(fingerprint: fingerprint, connection: connection)
            let first = TranslationUnitID(kind: .pdfPageRange, value: "0-0")
            #expect(try await provider.translationUnits().isEmpty)
            await #expect(throws: ChapterTextProviderError.sourceUnavailable(first)) {
                try await provider.sourceText(for: first)
            }
            #expect(document.unlock(withPassword: "fixture-user"))
            connection.connect(view)
            #expect(try await provider.translationUnits().map(\.value) == ["0-0", "1-1", "2-2"])
            let liveText = try await provider.sourceText(for: first)
            #expect(liveText.utf16.elementsEqual((document.page(at: 0)?.string ?? "").utf16))
            let blank = TranslationUnitID(kind: .pdfPageRange, value: "1-1")
            #expect(try await provider.sourceText(for: blank) == "")
            #expect(await provider.unit(after: first) == blank)
            #expect(view.document === document)
        }
    }

    @Test func locatorFingerprintAndLiveReplacementCannotRedirectAnOldProvider() async throws {
        try await withAsyncPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["old live source", "last"])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let provider = ReadrPDFLiveChapterTextProvider(fingerprint: fingerprint, connection: connection)
            let first = TranslationUnitID(kind: .pdfPageRange, value: "0-0")
            #expect(await provider.unit(containing: Locator(bookFingerprint: fingerprint, page: 99))?.value == "1-1")
            #expect(await provider.unit(containing: Locator(bookFingerprint: fingerprint, page: -1)) == nil)
            let other = DocumentFingerprint(contentSHA256: String(repeating: "8", count: 64),
                fileByteCount: 1234, format: .pdf)
            #expect(await provider.unit(containing: Locator(bookFingerprint: other, page: 0)) == nil)
            let replacement = try ReadrPDFSelectionFixture.document(texts: ["replacement source"])
            view.document = replacement
            connection.connect(view)
            #expect(try await provider.translationUnits().isEmpty)
            await #expect(throws: ChapterTextProviderError.sourceUnavailable(first)) {
                try await provider.sourceText(for: first)
            }
            let current = ReadrPDFLiveChapterTextProvider(fingerprint: fingerprint, connection: connection)
            #expect(try await current.sourceText(for: first).contains("replacement source"))
            connection.disconnect(view)
            #expect(await current.unit(containing: Locator(bookFingerprint: fingerprint, page: 0)) == nil)
            await #expect(throws: ChapterTextProviderError.sourceUnavailable(first)) {
                try await current.sourceText(for: first)
            }
        }
    }

    @Test func explicitHostInvalidationStopsFurtherExtractionWhileThePDFViewStillExists() async throws {
        try await withAsyncPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["live source"])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let provider = ReadrPDFLiveChapterTextProvider(fingerprint: fingerprint, connection: connection)
            let first = TranslationUnitID(kind: .pdfPageRange, value: "0-0")
            #expect(try await provider.sourceText(for: first).contains("live source"))
            provider.invalidate()
            #expect(try await provider.translationUnits().isEmpty)
            await #expect(throws: ChapterTextProviderError.sourceUnavailable(first)) {
                try await provider.sourceText(for: first)
            }
            #expect(view.document === document)
        }
    }

    @Test(arguments: [true, false])
    func realPDFPermissionsSeparateAccessibilityReadingFromCopyAndTranslation(accessibility: Bool) async throws {
        try await withAsyncPDFKitTestViews { views in
            let document = try permissionDocument(accessibility: accessibility)
            #expect(document.allowsCopying == false)
            #expect(document.allowsContentAccessibility == accessibility)
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            #expect(connection.capabilities.canReadText == accessibility)
            #expect(connection.capabilities.canSelectText == false)
            #expect(connection.capabilities.canSearchText == false)
            #expect(connection.capabilities.canCreateAnnotations == false)
            #expect((ReadrPDFPageSource.capture(pageIndex: 0, connection: connection) != nil) == accessibility)

            let provider = ReadrPDFLiveChapterTextProvider(fingerprint: fingerprint, connection: connection)
            let first = TranslationUnitID(kind: .pdfPageRange, value: "0-0")
            #expect(try await provider.translationUnits().isEmpty)
            await #expect(throws: ChapterTextProviderError.sourceUnavailable(first)) {
                try await provider.sourceText(for: first)
            }
            let facade = AIPDFKitDocumentFacade(document: document, pdfView: view)
            let structured = AIPDFDocumentProvider(fingerprint: fingerprint, facade: facade)
            let permissionError = AIPDFTextExtractionError.unavailable("This PDF does not allow text extraction for AI.")
            await #expect(throws: permissionError) { try await structured.snapshot() }
            await #expect(throws: permissionError) { try await structured.chunks() }
            await #expect(throws: permissionError) { try await structured.wholeBookManifest() }
            if accessibility {
                #expect(try await facade.text(forPage: 0).contains("permission fixture"))
            } else {
                await #expect(throws: AIDocumentProviderError.documentUnavailable) {
                    try await facade.text(forPage: 0)
                }
            }
        }
    }

    @Test func detachedFacadeCannotReadTextFromItsOldDocument() async throws {
        try await withAsyncPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["previous source"])
            let view = views.makeView(document: document)
            let facade = AIPDFKitDocumentFacade(document: document, pdfView: view)
            #expect(try await facade.text(forPage: 0).contains("previous source"))
            view.document = try ReadrPDFSelectionFixture.document(texts: ["new source"])
            await #expect(throws: AIDocumentProviderError.documentUnavailable) {
                try await facade.text(forPage: 0)
            }
        }
    }

    @Test func narrationAndStructuredContextUseTheCanonicalReadingPageWithoutMovingTheHiddenPDFView() async throws {
        try await withAsyncPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["old original page", "current reading page"])
            let view = views.makeView(document: document)
            view.autoScales = false
            view.scaleFactor = 1.5
            var position: PDFCanonicalPageBox? = PDFCanonicalPageBox(page: 1)
            let facade = AIPDFKitDocumentFacade(document: document, pdfView: view,
                currentPageIndexProvider: { [weak position] in position?.page })
            let provider = AIPDFDocumentProvider(fingerprint: fingerprint, facade: facade)
            #expect(document.index(for: try #require(view.currentPage)) == 0)
            #expect(facade.currentPageIndex == 1)
            let snapshot = try await provider.snapshot()
            let currentLocator = try #require(snapshot.currentLocator)
            #expect(currentLocator.page == 1)
            let narration = try await ReadrNarrationSourceBuilder.build(provider: provider, title: "Fixture", toc: [])
            #expect(narration.context.initialLocator?.page == 1)
            #expect(narration.text.contains("current reading page"))
            #expect(!narration.text.contains("old original page"))
            #expect(document.index(for: try #require(view.currentPage)) == 0)
            #expect(abs(view.scaleFactor - 1.5) < 0.001)
            position?.page = 99
            #expect(facade.currentPageIndex == nil)
            position = nil
            #expect(facade.currentPageIndex == nil)
            #expect(view.document === document)
        }
    }

    private func permissionDocument(accessibility: Bool) throws -> PDFDocument {
        let original = try ReadrPDFSelectionFixture.document(texts: ["permission fixture"])
        // SDK PDFDocument.h defines this write option as NSNumber containing
        // PDFAccessPermissions (an enum with individual bit values).
        let permissions = accessibility ? PDFAccessPermissions.allowsContentAccessibility.rawValue : 0
        let data = try #require(original.dataRepresentation(options: [
            PDFDocumentWriteOption.userPasswordOption: "fixture-user",
            PDFDocumentWriteOption.ownerPasswordOption: "fixture-owner",
            PDFDocumentWriteOption.accessPermissionsOption: NSNumber(value: permissions)
        ]))
        let document = try #require(PDFDocument(data: data))
        #expect(document.unlock(withPassword: "fixture-user"))
        return document
    }
}

@MainActor
private final class PDFCanonicalPageBox {
    var page: Int
    init(page: Int) { self.page = page }
}
#endif
