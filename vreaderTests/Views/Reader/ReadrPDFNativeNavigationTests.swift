#if canImport(UIKit)
import Foundation
import PDFKit
import QuartzCore
import Testing
import UIKit
@testable import vreader

@Suite("Readr PDF navigation paints the exact native target without replacing selection")
@MainActor
struct ReadrPDFNativeNavigationTests {
    @Test func nativeOutlineExplicitZoomIsAppliedToTheActualView() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Page one", "Page two"])
            let view = views.makeView(document: document)
            view.autoScales = true
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let target = ReadrPDFDestinationTarget(documentIdentity: try #require(connection.documentIdentity),
                pageIndex: 1, point: CGPoint(x: 40, y: 250), zoom: 1.75)
            let navigation = ReadrPDFNativeNavigation()
            #expect(navigation.navigate(to: target, connection: connection))
            #expect(view.currentPage === document.page(at: 1))
            #expect(abs(view.scaleFactor - 1.75) < 0.001)
            #expect(!view.autoScales)
            #expect(view.document === document)
            navigation.clear()
        }
    }

    @Test func outlineEntryWithoutZoomOrPointKeepsTheFittedScale() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Page one", "Page two", "Page three"])
            let entry = PDFOutline()
            entry.label = "Chapter"
            entry.destination = PDFDestination(page: try #require(document.page(at: 1)),
                at: CGPoint(x: kPDFDestinationUnspecifiedValue, y: kPDFDestinationUnspecifiedValue))
            let root = PDFOutline()
            root.insertChild(entry, at: 0)
            document.outlineRoot = root
            let view = views.makeView(document: document)
            view.autoScales = true
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let scale = view.scaleFactor
            let target = try #require(ReadrPDFOutlineSnapshot.items(in: connection).first?.destination)
            #expect(target.zoom == 0)
            let navigation = ReadrPDFNativeNavigation()
            #expect(navigation.navigate(to: target, connection: connection))
            #expect(view.currentPage === document.page(at: 1))
            #expect(abs(view.scaleFactor - scale) < 0.001)
            #expect(view.autoScales)
            navigation.clear()
        }
    }

    @Test func repeatedSamePageSearchPaintsOnlyTheRequestedOccurrence() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["needle first needle second"])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            let page = try #require(document.page(at: 0))
            let original = try #require(page.selection(for: (source.text as NSString).range(of: "first")))
            view.setCurrentSelection(original, animate: false)
            let selected = view.currentSelection
            let range = (source.text as NSString).range(of: "needle", options: .backwards)
            let navigation = ReadrPDFNativeNavigation()
            #expect(navigation.navigate(to: try #require(source.target(for: range)), connection: connection))
            let paint = try #require(view.highlightedSelections?.first)
            #expect(paint.range(at: 0, on: page) == range)
            #expect(view.currentSelection === selected)
            navigation.clear()
            #expect(view.highlightedSelections?.isEmpty != false)
            #expect(view.currentSelection === selected)
        }
    }

    @Test func continuousFitWidthSearchKeepsActualSourcePageAndPaint() async throws {
        try await withPDFKitTestViews { views in
            let filler = Array(repeating: "A line of original PDF text.", count: 16).joined(separator: "\n")
            let document = try ReadrPDFSelectionFixture.document(texts: [
                "Previous page", filler + "\nunique-target", "Following page"
            ])
            let view = views.makeView(document: document)
            view.displayMode = .singlePageContinuous
            view.displayDirection = .vertical
            view.autoScales = true
            view.layoutIfNeeded()
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 1, connection: connection))
            let page = try #require(document.page(at: 1))
            let range = (source.text as NSString).range(of: "unique-target")
            #expect(range.location != NSNotFound)
            let navigation = ReadrPDFNativeNavigation()
            #expect(navigation.navigate(to: try #require(source.target(for: range)), connection: connection))
            let paint = try #require(view.highlightedSelections?.first)
            #expect(view.currentPage === page)
            #expect(view.bounds.intersects(view.convert(paint.bounds(for: page), from: page)))
            #expect(paint.range(at: 0, on: page) == range)
            #expect(view.autoScales)
            navigation.clear()
        }
    }
    @Test func ambiguousLegacyQuoteCannotGuessTheFirstOccurrenceOrAnotherPage() {
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "needle", in: "needle first needle second") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "needle", in: "other page") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "", in: "text") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "café", in: "cafe\u{301}") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "needle", in: "a needle") == NSRange(location: 2, length: 6))
    }

    @Test func quoteContextCannotMatchHalfAnEmojiInHebrewText() {
        let quote = "שָׁלוֹם"
        let replacement = "\u{FFFD}"
        let before = "🙂" + quote + " · " + replacement + quote
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: quote, in: before, before: replacement)
            == (before as NSString).range(of: quote, options: .backwards))

        let after = quote + "🙂 · " + quote + replacement
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: quote, in: after, after: replacement)
            == (after as NSString).range(of: quote, options: .backwards))
    }

    @Test func overlappingLiteralMatchesRemainAmbiguousUnlessContextSelectsOne() {
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaa") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaa", before: "a")
            == NSRange(location: 1, length: 2))
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaa", after: "a")
            == NSRange(location: 0, length: 2))
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "aa", in: "aaaa", before: "a", after: "a")
            == NSRange(location: 1, length: 2))
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "😀😀", in: "😀😀😀") == nil)
        #expect(ReadrPDFQuoteResolver.uniqueRange(of: "😀😀", in: "😀😀😀", before: "😀")
            == NSRange(location: 2, length: 4))
    }

    @Test func nativeOutlineZeroZoomKeepsCurrentScaleAndRejectsAReplacementDocument() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Page one", "Page two"])
            let view = views.makeView(document: document)
            view.autoScales = false
            view.scaleFactor = 1.5
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let target = ReadrPDFDestinationTarget(documentIdentity: try #require(connection.documentIdentity),
                pageIndex: 1, point: CGPoint(x: 40, y: 250), zoom: 0)
            let navigation = ReadrPDFNativeNavigation()
            #expect(navigation.navigate(to: target, connection: connection))
            #expect(view.currentPage === document.page(at: 1))
            #expect(abs(view.scaleFactor - 1.5) < 0.001)
            view.document = try ReadrPDFSelectionFixture.document(texts: ["Replacement"])
            connection.connect(view)
            #expect(!navigation.navigate(to: target, connection: connection))
            navigation.clear()
        }
    }
}

// Own each native view and any window mounted for it so assertion failures
// still end the document's native session.
@MainActor
final class PDFKitTestViewScope {
    private var views: [PDFView] = []
    private var windows: [UIWindow] = []

    func makeView(document: PDFDocument) -> PDFView {
        // Async cases do not have a single local autorelease pool around their
        // body. End the native setup pool before the next suspension.
        autoreleasepool {
            let view = ReadrPDFSelectionFixture.view(document: document)
            views.append(view)
            return view
        }
    }

    func mount(_ view: PDFView) -> UIWindow {
        autoreleasepool {
            let window = UIWindow(frame: view.bounds)
            let host = UIViewController()
            window.rootViewController = host
            host.view.addSubview(view)
            windows.append(window)
            window.isHidden = false
            window.layoutIfNeeded()
            return window
        }
    }

    fileprivate func close() -> [PDFKitFixtureViewWitness] {
        let witnesses = views.map(PDFKitFixtureViewWitness.init)
        // End native selection and rendering while mounted fixtures still
        // have their host, then detach and release the entire hierarchy.
        // End first-responder ownership before the test window leaves the
        // scene. Teardown must not schedule a new animated selection change.
        let wasMounted = !windows.isEmpty
        UIView.performWithoutAnimation {
            for window in windows { window.endEditing(true) }
            for view in views {
                if view.currentSelection != nil { view.clearSelection() }
                view.document = nil
                view.removeFromSuperview()
            }
            for window in windows {
                window.isHidden = true
                window.rootViewController = nil
            }
        }
        if wasMounted { CATransaction.flush() }
        windows.removeAll()
        views.removeAll()
        return witnesses
    }
}

@MainActor
func withPDFKitTestViews<Value>(sourceLocation: SourceLocation = #_sourceLocation,
    _ test: @MainActor (PDFKitTestViewScope) throws -> Value) async throws -> Value {
    let (result, witnesses) = autoreleasepool {
        let scope = PDFKitTestViewScope()
        let outcome = Result { try test(scope) }
        return (outcome, scope.close())
    }
    try await drainPDFKitFixtureViews(witnesses, sourceLocation: sourceLocation)
    return try result.get()
}

@MainActor
func withAsyncPDFKitTestViews(sourceLocation: SourceLocation = #_sourceLocation,
    _ test: @MainActor (PDFKitTestViewScope) async throws -> Void) async throws {
    let scope = PDFKitTestViewScope()
    let result: Result<Void, Error>
    do {
        try await test(scope)
        result = .success(())
    } catch {
        result = .failure(error)
    }
    let witnesses = autoreleasepool { scope.close() }
    try await drainPDFKitFixtureViews(witnesses, sourceLocation: sourceLocation)
    try result.get()
}
#endif
