#if canImport(UIKit)
import Foundation
import PDFKit
import UIKit
import Testing
@testable import vreader

/// Diagnostic controls for the observed native failure in
/// ReadrPDFThumbnailTests.connectionDoesNotRetainTheReader. That original
/// immediate assertion is deliberately unchanged. These controls distinguish
/// PDFKit's own deferred work from ownership introduced by our connection.
@Suite("Readr PDF ownership diagnostic controls", .serialized)
@MainActor
struct ReadrPDFOwnershipDiagnostics {
    @Test func unconnectedLoadedViewHasTheSameImmediateOwnershipContract() {
        weak var view: PDFView?
        autoreleasepool { view = makeLoadedView() }
        print("READR_PDF_OWNERSHIP bare_immediate_alive=\(view != nil)")
        #expect(view == nil)
    }

    @Test func observeMatchedBareAndConnectedViewsAcrossMainRunLoop() async throws {
        let connection = ReadrPDFViewConnection()
        weak var bare: PDFView?
        weak var connected: PDFView?
        autoreleasepool {
            let bareView = makeLoadedView()
            let connectedView = makeLoadedView()
            bare = bareView
            connected = connectedView
            connection.connect(connectedView)
        }
        let start = ContinuousClock.now
        // Bounded diagnostic observations, not a replacement for the existing
        // immediate ownership gate. Sleeping suspends this task so UIKit and
        // PDFKit can finish scheduled main-run-loop work.
        for milliseconds in [0, 50, 250, 500, 1_000, 2_000] {
            let deadline = start.advanced(by: .milliseconds(milliseconds))
            try await ContinuousClock().sleep(until: deadline)
            print("READR_PDF_OWNERSHIP elapsed_ms=\(milliseconds) bare_alive=\(bare != nil) connected_alive=\(connected != nil) handle_alive=\(connection.pdfView != nil)")
        }
        #expect(bare == nil)
        #expect(connected == nil)
        #expect(connection.pdfView == nil)
    }

    /// Identical document, frame, scale policy and display mode to the failing
    /// ownership test. No explicit document clearing or disconnect is used.
    private func makeLoadedView() -> PDFView {
        let document = PDFDocument()
        let page = PDFPage()
        page.setBounds(CGRect(x: 0, y: 0, width: 612, height: 792), for: .mediaBox)
        document.insert(page, at: 0)
        let view = PDFView(frame: CGRect(x: 0, y: 0, width: 612, height: 792))
        view.autoScales = false
        view.displayMode = .singlePageContinuous
        view.document = document
        return view
    }
}
#endif
