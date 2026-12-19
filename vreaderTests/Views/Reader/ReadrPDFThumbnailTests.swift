// PDF and precise 1/40/501-page fixtures have no matching real book in the
// repository. Deterministic native PDFKit documents exercise connection and
// lifecycle semantics; screenshots/gesture acceptance remain native UI gates.
#if canImport(UIKit)
import Testing
import PDFKit
import UIKit
@testable import vreader

@Suite("Readr PDF thumbnails — live document ownership", .serialized)
@MainActor
struct ReadrPDFThumbnailTests {
    @Test(arguments: [1, 40, 501])
    func thumbnailUsesTheExistingDocument(pageCount: Int) async throws {
        try await withNativeFixture { fixture in
            let document = makeDocument(pageCount: pageCount)
            let pdfView = fixture.trackView(makeView(document: document))
            let connection = fixture.connection
            connection.connect(pdfView)
            let strip = fixture.makeStrip()

            #expect(strip.pdfView === pdfView)
            #expect(strip.pdfView?.document === document)
            #expect(strip.pdfView?.document?.pageCount == pageCount)
            #expect(strip.layoutMode == .horizontal)
            #expect(strip.thumbnailSize == CGSize(width: 18, height: 26))
            #expect(strip.accessibilityTraits.contains(.adjustable))
            #expect(!strip.isOpaque)
            strip.accessibilityDecrement()
            #expect(pdfView.currentPage === document.page(at: 0))
            strip.accessibilityIncrement()
            let next = min(pageCount - 1, 1)
            #expect(pdfView.currentPage === document.page(at: next))
            #expect(strip.accessibilityValue == ReadrPDFPageIndicator.pageLabel(index: next, total: pageCount))
            strip.accessibilityDecrement()
            #expect(pdfView.currentPage === document.page(at: 0))
        }
    }

    @Test func stripCanMountBeforeDocumentArrives() async throws {
        try await withNativeFixture { fixture in
            let connection = fixture.connection
            let strip = fixture.makeStrip()
            #expect(strip.pdfView == nil)
            let view = fixture.trackView(makeView(document: makeDocument(pageCount: 2)))
            connection.connect(view)
            ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
            #expect(strip.pdfView === view)
        }
    }

    @Test func repeatedUpdateAndStripRecreationPreservePageAndZoom() async throws {
        try await withNativeFixture { fixture in
            let document = makeDocument(pageCount: 40)
            let view = fixture.trackView(makeView(document: document))
            let page = try #require(document.page(at: 23))
            view.go(to: page)
            view.scaleFactor = 1.5
            let connection = fixture.connection
            connection.connect(view)
            let strip = fixture.makeStrip()
            for _ in 0..<5 {
                ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
            }
            ReadrPDFThumbnailStrip.disconnect(strip)
            let reopened = fixture.makeStrip()
            #expect(reopened.pdfView === view)
            #expect(view.currentPage === page)
            #expect(view.scaleFactor == 1.5)
            #expect(view.document === document)
        }
    }

    @Test func nativePageChangesShareTheSameView() async throws {
        try await withNativeFixture { fixture in
            let document = makeDocument(pageCount: 3)
            let view = fixture.trackView(makeView(document: document))
            let connection = fixture.connection
            connection.connect(view)
            let strip = fixture.makeStrip()
            let last = try #require(document.page(at: 2))
            strip.pdfView?.go(to: last)
            #expect(view.currentPage === last)
            #expect(document.index(for: try #require(view.currentPage)) == 2)
        }
    }

    @Test func replacingDocumentRebindsWithoutCopyingIt() async throws {
        try await withNativeFixture { fixture in
            let first = fixture.trackView(makeView(document: makeDocument(pageCount: 1)))
            let second = fixture.trackView(makeView(document: makeDocument(pageCount: 4)))
            let connection = fixture.connection
            connection.connect(first)
            let strip = fixture.makeStrip()
            connection.connect(second)
            connection.disconnect(first)
            ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
            #expect(connection.pdfView === second)
            #expect(strip.pdfView === second)
            #expect(strip.pdfView?.document === second.document)
        }
    }

    @Test func detachingBridgeReleasesTheThumbnailTarget() async throws {
        try await withNativeFixture { fixture in
            let view = fixture.trackView(makeView(document: makeDocument(pageCount: 1)))
            let connection = fixture.connection
            connection.connect(view)
            let strip = fixture.makeStrip()
            connection.disconnect(view)
            ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
            #expect(connection.pdfView == nil)
            #expect(strip.pdfView == nil)
        }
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

    @Test func noDocumentDoesNotConnectThumbnails() async throws {
        try await withNativeFixture { fixture in
            let connection = fixture.connection
            connection.connect(fixture.trackView(PDFView()))
            let strip = fixture.makeStrip()
            #expect(strip.pdfView == nil)
        }
    }

    @Test func lockedDocumentConnectsOnlyAfterUnlock() async throws {
        try await withNativeFixture { fixture in
            let original = makeDocument(pageCount: 2)
            let data = try #require(original.dataRepresentation(options: [
                PDFDocumentWriteOption.userPasswordOption: "reader-password",
                PDFDocumentWriteOption.ownerPasswordOption: "owner-password"
            ]))
            let locked = try #require(PDFDocument(data: data))
            #expect(locked.isLocked)
            let view = fixture.trackView(makeView(document: locked))
            let connection = fixture.connection
            connection.connect(view)
            let strip = fixture.makeStrip()
            #expect(strip.pdfView == nil)
            #expect(locked.unlock(withPassword: "reader-password"))
            connection.connect(view)
            ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
            #expect(strip.pdfView === view)
            #expect(strip.pdfView?.document === locked)
        }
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

    private func withNativeFixture(
        sourceLocation: SourceLocation = #_sourceLocation,
        _ test: (NativeFixture) throws -> Void
    ) async throws {
        let (result, witnesses) = autoreleasepool {
            let fixture = NativeFixture()
            let result = Result { try test(fixture) }
            return (result, fixture.dismantle())
        }

        try await drainPDFKitFixtureViews(witnesses, sourceLocation: sourceLocation)
        try result.get()
    }

    @MainActor
    private final class NativeFixture {
        let connection = ReadrPDFViewConnection()
        private var views: [PDFView] = []
        private var strips: [PDFThumbnailView] = []

        func trackView(_ view: PDFView) -> PDFView {
            views.append(view)
            return view
        }

        func makeStrip() -> PDFThumbnailView {
            let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
            strips.append(strip)
            return strip
        }

        func dismantle() -> [PDFKitFixtureViewWitness] {
            // These native strips were created directly, so SwiftUI will never
            // call dismantleUIView. Unbind them before ending each layout session.
            for strip in strips {
                ReadrPDFThumbnailStrip.disconnect(strip)
            }
            for view in views {
                connection.disconnect(view)
                view.document = nil
            }
            let witnesses = views.map(PDFKitFixtureViewWitness.init) + strips.map(PDFKitFixtureViewWitness.init)
            views.removeAll()
            strips.removeAll()
            return witnesses
        }
    }
}

@MainActor
final class PDFKitFixtureViewWitness {
    weak var view: UIView?

    init(_ view: UIView) {
        self.view = view
    }
}

@MainActor
func drainPDFKitFixtureViews(
    _ witnesses: [PDFKitFixtureViewWitness], sourceLocation: SourceLocation = #_sourceLocation
) async throws {
    // Let enqueued native cleanup run even when the weak views are already nil.
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    while witnesses.contains(where: { $0.view != nil }) && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(50))
    }
    let remaining = witnesses.filter { $0.view != nil }.count
    #expect(remaining == 0, "PDFKit retained dismantled fixture views", sourceLocation: sourceLocation)
}
#endif

#if canImport(UIKit)
import CoreGraphics

extension ReadrPDFThumbnailTests {
    @Test func keyboardRegionExpansionAllowsPlainPDFAndKeepsTheLiveIdentity() async throws {
        try await withNativeFixture { fixture in
            let document = try keyboardPolicyDocument()
            let reference = try #require(document.documentRef)
            let catalog = try #require(reference.catalog)
            var form: CGPDFObjectRef?
            #expect(!CGPDFDictionaryGetObject(catalog, "AcroForm", &form))
            let view = fixture.trackView(makeView(document: document))
            let connection = fixture.connection
            connection.connect(view)

            #expect(connection.permitsKeyboardRegionExpansion)
            #expect(connection.pdfView === view)
            #expect(connection.pdfView?.document === document)
            let identity = connection.documentIdentity
            let generation = connection.generation
            connection.connect(view)
            #expect(connection.permitsKeyboardRegionExpansion)
            #expect(connection.documentIdentity == identity)
            #expect(connection.generation == generation)
        }
    }

    @Test func keyboardRegionExpansionKeepsRealTextWidgetsKeyboardAware() async throws {
        try await withNativeFixture { fixture in
            let document = try keyboardPolicyDocument(
                catalogEntries: "/AcroForm << /Fields [5 0 R] /DA (/Helv 12 Tf 0 g) /DR << /Font << /Helv 6 0 R >> >> >>", includesTextWidget: true)
            let page = try #require(document.page(at: 0))
            let annotation = try #require(page.annotations.first)
            #expect(annotation.widgetFieldType == .text)
            #expect(!annotation.isReadOnly)
            let view = fixture.trackView(makeView(document: document))
            let connection = fixture.connection
            connection.connect(view)

            #expect(!connection.permitsKeyboardRegionExpansion)
            #expect(connection.pdfView === view)
            #expect(connection.pdfView?.document === document)
        }
    }

    @Test func keyboardRegionExpansionRejectsWrongTypedAndNullFormEntries() async throws {
        try await withNativeFixture { fixture in
            // Each case is a real parsed one-page PDF; the decision is not substituted.
            for entry in ["/AcroForm true", "/AcroForm null", "/XFA (unexpected)"] {
                let document = try keyboardPolicyDocument(catalogEntries: entry)
                let reference = try #require(document.documentRef)
                let catalog = try #require(reference.catalog)
                let key = entry.hasPrefix("/XFA") ? "XFA" : "AcroForm"
                // Fixture requirement, not a skip: a normalized-away key cannot
                // establish rejection of a present malformed form entry.
                try #require(keyboardPolicyCatalogKeys(catalog).contains(key))
                let view = fixture.trackView(makeView(document: document))
                let connection = ReadrPDFViewConnection()
                connection.connect(view)
                #expect(!connection.permitsKeyboardRegionExpansion)
                #expect(connection.pdfView?.document === document)
            }
        }
    }

    @Test func keyboardRegionExpansionFailsClosedWithoutDocumentOrCatalog() async throws {
        try await withNativeFixture { fixture in
            let connection = fixture.connection
            let view = fixture.trackView(PDFView(frame: CGRect(x: 0, y: 0, width: 612, height: 792)))
            #expect(!connection.permitsKeyboardRegionExpansion)
            connection.connect(view)
            #expect(!connection.permitsKeyboardRegionExpansion)
            #expect(connection.documentIdentity == nil)

            // Require an actual absent catalog rather than substituting the decision.
            let empty = PDFDocument()
            try #require(empty.documentRef?.catalog == nil)
            view.document = empty
            connection.connect(view)
            #expect(!connection.permitsKeyboardRegionExpansion)

            view.document = nil
            #expect(!connection.permitsKeyboardRegionExpansion)
            connection.connect(view)
            #expect(connection.documentIdentity == nil)
            #expect(!connection.permitsKeyboardRegionExpansion)
        }
    }

    @Test func keyboardRegionExpansionReevaluatesTheSameDocumentAfterUnlock() async throws {
        try await withNativeFixture { fixture in
            let plain = try keyboardPolicyDocument()
            let data = try #require(plain.dataRepresentation(options: [
                PDFDocumentWriteOption.userPasswordOption: "reader-keyboard-policy",
                PDFDocumentWriteOption.ownerPasswordOption: "owner-keyboard-policy"
            ]))
            let locked = try #require(PDFDocument(data: data))
            try #require(locked.isLocked)
            let view = fixture.trackView(makeView(document: locked))
            let connection = fixture.connection
            connection.connect(view)
            let identity = connection.documentIdentity
            #expect(!connection.permitsKeyboardRegionExpansion)

            try #require(locked.unlock(withPassword: "reader-keyboard-policy"))
            connection.connect(view)
            #expect(connection.documentIdentity == identity)
            #expect(connection.permitsKeyboardRegionExpansion)
            #expect(connection.pdfView?.document === locked)
        }
    }

    @Test func keyboardRegionExpansionRejectsStaleDocumentAndLateDisconnect() async throws {
        try await withNativeFixture { fixture in
            let plain = try keyboardPolicyDocument()
            let form = try keyboardPolicyDocument(
                catalogEntries: "/AcroForm << /Fields [5 0 R] /DA (/Helv 12 Tf 0 g) /DR << /Font << /Helv 6 0 R >> >> >>", includesTextWidget: true)
            let first = fixture.trackView(makeView(document: plain))
            let connection = fixture.connection
            connection.connect(first)
            let firstIdentity = connection.documentIdentity
            #expect(connection.permitsKeyboardRegionExpansion)

            // PDFKit replacement before connect must not inherit the old true snapshot.
            first.document = form
            #expect(!connection.permitsKeyboardRegionExpansion)
            connection.connect(first)
            #expect(connection.documentIdentity != firstIdentity)
            #expect(!connection.permitsKeyboardRegionExpansion)

            let second = fixture.trackView(makeView(document: plain))
            connection.connect(second)
            #expect(connection.permitsKeyboardRegionExpansion)
            connection.disconnect(first)
            #expect(connection.pdfView === second)
            #expect(connection.permitsKeyboardRegionExpansion)
            connection.disconnect(second)
            #expect(!connection.permitsKeyboardRegionExpansion)
            #expect(connection.documentIdentity == nil)
        }
    }

    private func keyboardPolicyCatalogKeys(_ catalog: CGPDFDictionaryRef) -> [String] {
        var keys: [String] = []
        withUnsafeMutablePointer(to: &keys) { state in
            CGPDFDictionaryApplyFunction(catalog, { key, _, context in
                guard let context else { return }
                context.assumingMemoryBound(to: [String].self).pointee.append(String(cString: key))
            }, state)
        }
        return keys
    }

    /// A small actual PDF with accurate object offsets. Optional catalog entries
    /// deliberately include malformed form values that PDFKit's writer may repair.
    private func keyboardPolicyDocument(
        catalogEntries: String = "", includesTextWidget: Bool = false
    ) throws -> PDFDocument {
        let annotations = includesTextWidget ? "/Annots [5 0 R]" : ""
        var objects = [
            "<< /Type /Catalog /Pages 2 0 R \(catalogEntries) >>",
            "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << >> /Contents 4 0 R \(annotations) >>",
            "<< /Length 4 >>\nstream\nq\nQ\nendstream"
        ]
        if includesTextWidget {
            objects.append(
                "<< /Type /Annot /Subtype /Widget /FT /Tx /T (KeyboardField) /V () /Rect [32 32 240 64] /P 3 0 R /F 4 >>")
            objects.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
        }
        var data = Data("%PDF-1.7\n".utf8)
        var offsets: [Int] = []
        for (index, object) in objects.enumerated() {
            offsets.append(data.count)
            data.append(contentsOf: "\(index + 1) 0 obj\n\(object)\nendobj\n".utf8)
        }
        let crossReferenceOffset = data.count
        data.append(contentsOf: "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n".utf8)
        for offset in offsets {
            let digits = String(offset)
            let padded = String(repeating: "0", count: 10 - digits.count) + digits
            data.append(contentsOf: "\(padded) 00000 n \n".utf8)
        }
        data.append(contentsOf:
            "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(crossReferenceOffset)\n%%EOF\n".utf8)
        let document = try #require(PDFDocument(data: data))
        try #require(document.pageCount == 1)
        return document
    }
}
#endif
