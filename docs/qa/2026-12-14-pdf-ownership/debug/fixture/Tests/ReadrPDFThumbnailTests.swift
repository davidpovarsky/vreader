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
