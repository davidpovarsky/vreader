// PDF and precise 1/40/501-page fixtures have no matching real book in the
// repository. Deterministic native PDFKit documents exercise connection and
// lifecycle semantics; screenshots/gesture acceptance remain native UI gates.
#if canImport(UIKit)
import Testing
import PDFKit
import UIKit
@testable import vreader

@Suite("Readr PDF thumbnails — live document ownership")
@MainActor
struct ReadrPDFThumbnailTests {
    @Test(arguments: [1, 40, 501])
    func thumbnailUsesTheExistingDocument(pageCount: Int) throws {
        let document = makeDocument(pageCount: pageCount)
        let pdfView = makeView(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(pdfView)
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)

        #expect(strip.pdfView === pdfView)
        #expect(strip.pdfView?.document === document)
        #expect(strip.pdfView?.document?.pageCount == pageCount)
        #expect(strip.layoutMode == .horizontal)
        #expect(strip.thumbnailSize == CGSize(width: 96, height: 128))
    }

    @Test func stripCanMountBeforeDocumentArrives() {
        let connection = ReadrPDFViewConnection()
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        #expect(strip.pdfView == nil)
        let view = makeView(document: makeDocument(pageCount: 2))
        connection.connect(view)
        ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
        #expect(strip.pdfView === view)
    }

    @Test func repeatedUpdateAndStripRecreationPreservePageAndZoom() throws {
        let document = makeDocument(pageCount: 40)
        let view = makeView(document: document)
        let page = try #require(document.page(at: 23))
        view.go(to: page)
        view.scaleFactor = 1.5
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        for _ in 0..<5 {
            ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
        }
        ReadrPDFThumbnailStrip.disconnect(strip)
        let reopened = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        #expect(reopened.pdfView === view)
        #expect(view.currentPage === page)
        #expect(view.scaleFactor == 1.5)
        #expect(view.document === document)
    }

    @Test func nativePageChangesShareTheSameView() throws {
        let document = makeDocument(pageCount: 3)
        let view = makeView(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        let last = try #require(document.page(at: 2))
        strip.pdfView?.go(to: last)
        #expect(view.currentPage === last)
        #expect(document.index(for: try #require(view.currentPage)) == 2)
    }

    @Test func replacingDocumentRebindsWithoutCopyingIt() {
        let first = makeView(document: makeDocument(pageCount: 1))
        let second = makeView(document: makeDocument(pageCount: 4))
        let connection = ReadrPDFViewConnection()
        connection.connect(first)
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        connection.connect(second)
        connection.disconnect(first)
        ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
        #expect(connection.pdfView === second)
        #expect(strip.pdfView === second)
        #expect(strip.pdfView?.document === second.document)
    }

    @Test func detachingBridgeReleasesTheThumbnailTarget() {
        let view = makeView(document: makeDocument(pageCount: 1))
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        connection.disconnect(view)
        ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
        #expect(connection.pdfView == nil)
        #expect(strip.pdfView == nil)
    }

    @Test func connectionDoesNotRetainTheReader() async throws {
        let connection = ReadrPDFViewConnection()
        weak var weakView: PDFView?
        autoreleasepool {
            let view = makeView(document: makeDocument(pageCount: 1))
            weakView = view
            connection.connect(view)
            #expect(connection.pdfView === view)
        }
        // Native control on iOS 27.2: even an unconnected loaded PDFView
        // survives its autorelease pool while PDFKit schedules layout work.
        // Allow that work to finish, but keep both release assertions and
        // a hard deadline. A strong reference in the connection still fails.
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while weakView != nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(weakView == nil)
        #expect(connection.pdfView == nil)
    }

    @Test func noDocumentDoesNotConnectThumbnails() {
        let connection = ReadrPDFViewConnection()
        connection.connect(PDFView())
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        #expect(strip.pdfView == nil)
    }

    @Test func lockedDocumentConnectsOnlyAfterUnlock() throws {
        let original = makeDocument(pageCount: 2)
        let data = try #require(original.dataRepresentation(options: [
            PDFDocumentWriteOption.userPasswordOption: "reader-password",
            PDFDocumentWriteOption.ownerPasswordOption: "owner-password"
        ]))
        let locked = try #require(PDFDocument(data: data))
        #expect(locked.isLocked)
        let view = makeView(document: locked)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        #expect(strip.pdfView == nil)
        #expect(locked.unlock(withPassword: "reader-password"))
        connection.connect(view)
        ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
        #expect(strip.pdfView === view)
        #expect(strip.pdfView?.document === locked)
    }

    private func makeDocument(pageCount: Int) -> PDFDocument {
        let document = PDFDocument()
        for index in 0..<pageCount {
            let page = PDFPage()
            page.setBounds(CGRect(x: 0, y: 0, width: 612, height: 792), for: .mediaBox)
            document.insert(page, at: index)
        }
        return document
    }

    private func makeView(document: PDFDocument) -> PDFView {
        let view = PDFView(frame: CGRect(x: 0, y: 0, width: 612, height: 792))
        view.autoScales = false
        view.displayMode = .singlePageContinuous
        view.document = document
        return view
    }
}
#endif
