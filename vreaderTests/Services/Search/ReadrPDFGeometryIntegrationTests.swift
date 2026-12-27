#if canImport(UIKit)
import CoreText
import PDFKit
import Testing
import UIKit
@testable import vreader

@Suite("Hebrew PDF page text, hit positions and drag geometry", .serialized)
@MainActor
struct ReadrPDFGeometryIntegrationTests {
    @Test func mappedSelectionActionsAndSavedQuoteUseTheSameLines() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try Columns(mode: "words")
            let page = try #require(fixture.document.page(at: 0))
            let view = views.makeView(document: fixture.document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let snapshot = try #require(ReadrPDFSelectionSnapshot.capture(
                from: CGPoint(x: 427, y: 555), to: CGPoint(x: 427, y: 523), on: page, in: view))
            let event = try #require(snapshot.events.first)
            #expect(event.selectedText == snapshot.selectedText)
            #expect(snapshot.selectedText.contains(Columns.right[4]))
            let target = try #require(snapshot.narrationTarget(in: connection))
            let source = try #require(ReadrPDFPageSource.capture(pageIndex: 0, connection: connection))
            #expect(target.expectedText == snapshot.selectedText)
            #expect(target.narrationUTF16Offset(in: source.text) != nil)
            let saved = ReadrPDFAnnotationTarget(bookFingerprintKey: "fixture", pageIndex: 0,
                anchor: event.anchor, expectedText: event.selectedText)
            let restored = try #require(ReadrPDFAnnotationNavigation.textTarget(
                for: saved, fingerprint: "fixture", connection: connection))
            #expect(restored == target)
            if case .pdf(_, let normalized) = event.anchor {
                let projected = ReadrPDFAnnotationNavigation.ranges(on: page, normalized: normalized,
                    quote: snapshot.selectedText)
                let expectedRange = try #require(target.validatedRange(in: source.text))
                #expect(projected == [expectedRange])
            } else {
                Issue.record("Mapped selections must keep PDF anchors")
            }
            let selection = try #require(ReadrPDFNavigationResolver.selection(for: restored, in: connection))
            #expect(selection.bounds(for: page).minX > 240)
            #expect(view.currentSelection == nil)
        }
    }

    @Test func dragWithOneUnreadableGlyphRestoresTheExactListenRange() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["abcdef"])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let page = try #require(document.page(at: 0))
            let original = ReadrPDFPageGeometry.model(for: page)
            let model = ReadrPDFPageText(source: original.source, glyphs: original.entries
                .map(\.glyph).filter { $0.range.location != 2 })
            let first = try #require(model.bounds(at: 0))
            let last = try #require(model.bounds(at: 5))
            let snapshot = ReadrPDFPageGeometry.withModel(model, on: page) {
                ReadrPDFSelectionSnapshot.capture(from: CGPoint(x: first.midX, y: first.midY),
                    to: CGPoint(x: last.midX, y: last.midY), on: page, in: view)
            }
            let drag = try #require(snapshot)
            let event = try #require(drag.events.first)
            let saved = ReadrPDFAnnotationTarget(bookFingerprintKey: "test", pageIndex: 0,
                anchor: event.anchor, expectedText: event.selectedText)
            let (restored, listen) = ReadrPDFPageGeometry.withModel(model, on: page) {
                (ReadrPDFAnnotationNavigation.textTarget(for: saved, fingerprint: "test", connection: connection),
                 drag.narrationTarget(in: connection))
            }
            let target = try #require(listen)
            #expect(restored == target)
            #expect(target.validatedRange(in: model.text) == NSRange(location: 0, length: 6))
        }
    }

    @Test func indexedSnippetsRespectTheColumnBoundary() {
        let text = "אב גד הו זח\u{2029}ים קל טל בן"
        let snippet = SearchQueryExecutor.extractSnippet(from: text, matchStart: 9, matchEnd: 11,
                                                         contextChars: 40, isPDF: true)
        #expect(snippet.contains("<b>זח</b>"))
        #expect(!snippet.contains("ים קל"))
    }

    @Test func fileIndexUsesTheSameLogicalColumns() async throws {
        let fixture = try Columns(mode: "words")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        let data = try #require(fixture.document.dataRepresentation())
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
            fileByteCount: 500, format: .pdf)
        let units = try await PDFTextExtractor().extractTextUnits(from: url, fingerprint: fingerprint)
        #expect(units.first?.sourceUnitId == "pdf:page:0")
        #expect(units.first?.text.contains("ומקור דברי רבינו") == true)
    }

    @Test func indexingAndNarrationUseTheSamePageAsLiveSearch() async throws {
        try await withAsyncPDFKitTestViews { views in
            let fixture = try Columns(mode: "words")
            let view = views.makeView(document: fixture.document)
            let connection = ReadrPDFViewConnection()
            connection.connect(view)
            defer { connection.disconnect(view) }
            let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
                fileByteCount: 500, format: .pdf)
            let store = try SearchIndexStore()
            let service = SearchService(store: store)
            let vm = SearchViewModel(searchService: service, bookFingerprint: fingerprint,
                debounceInterval: .seconds(3600), sourceUnavailableReason: "Preparing")
            defer { vm.cancelPendingSearch() }
            await ReadrPDFSearchIndexSession().prepare(fingerprint: fingerprint, connection: connection,
                service: service, store: store, viewModel: vm)
            let facade = AIPDFKitDocumentFacade(document: fixture.document, pdfView: view)
            let spoken = try await facade.text(forPage: 0)
            #expect(spoken.contains("ומקור דברי רבינו"))
            let results = try await service.search(query: "דברי", bookFingerprint: fingerprint, page: 0, pageSize: 20)
            let target = try #require(results.results.compactMap(\.pdfTextTarget).first { $0.expectedText == "דברי" })
            #expect(target.validatedRange(in: spoken) != nil)
            let resolved = try #require(ReadrPDFNavigationResolver.selection(for: target, in: connection))
            let page = try #require(fixture.document.page(at: 0))
            #expect(resolved.bounds(for: page).maxX < 240)
        }
    }

    @Test(arguments: ["words", "visual"])
    func justifiedColumnsReadRightFirstWithWordBoundaries(mode: String) throws {
        let fixture = try Columns(mode: mode)
        let page = try #require(fixture.document.page(at: 0))
        let model = ReadrPDFPageGeometry.model(for: page)
        let expected = (Columns.right + Columns.left).joined(separator: " ")
        #expect(model.text.split(whereSeparator: \.isWhitespace).joined(separator: " ") == expected)
    }

    @Test(arguments: ["words", "visual"])
    func dragIncludesWholeInterveningLineAndNeverCrossesTheGutter(mode: String) throws {
        let fixture = try Columns(mode: mode)
        let page = try #require(fixture.document.page(at: 0))
        let model = ReadrPDFPageGeometry.model(for: page)
        // Probe coordinates are on baselines 552 and 520 (rows four and six).
        let start = CGPoint(x: 427, y: 555)
        let end = CGPoint(x: 427, y: 523)
        let span = try #require(model.selection(from: start, to: end))
        let reversed = try #require(model.selection(from: end, to: start))
        let text = span.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(text.hasPrefix(Columns.right[3] + " " + Columns.right[4] + " ב"))
        #expect(reversed.range == span.range)
        #expect(reversed.rectangles == span.rectangles)
        #expect((model.text as NSString).substring(with: span.range) == span.text)
        #expect(span.rectangles.allSatisfy { $0.minX > 240 && $0.minY > 510 && $0.maxY < 568 })
        let middle = span.rectangles.filter { $0.minY <= 539 && $0.maxY >= 539 }
        let bounds = middle.reduce(CGRect.null) { $0.union($1) }
        #expect(bounds.minX < 255 && bounds.maxX > 423)
    }

    @Test(arguments: ["words", "visual"])
    func repeatedSubstringUsesAuthoredWordPositionAndLogicalContext(mode: String) async throws {
        let fixture = try Columns(mode: mode)
        let page = try #require(fixture.document.page(at: 0))
        let model = ReadrPDFPageGeometry.model(for: page)
        for searchMode in [ReadrPDFSearchMode.literal, .normalized, .hebrewSpacing] {
            let hits = try await ReadrPDFNativeFind.matches(
                document: fixture.document, query: "דברי", mode: searchMode)
            try #require(hits.count == 2)
            #expect(hits[0].snippet.contains("ואין דבריו"))
            #expect(hits[1].snippet.contains("ומקור דברי רבינו"))
            for (hit, word) in zip(hits, ["דבריו", "דברי"]) {
                let range = try #require(hit.range)
                #expect(hit.pageText == model.text)
                #expect(hit.rawText == "דברי")
                #expect(range.length == 4)
                let span = try #require(model.span(for: range))
                let selection = try #require(ReadrPDFPageGeometry.selection(for: span, on: page))
                // The oracle comes from the PDF author, independent of PDFKit text indices.
                let placed = try #require(fixture.wordBounds[word])
                let expected = placed.insetBy(dx: -2, dy: -4)
                for box in [span.rectangles.reduce(CGRect.null) { $0.union($1) }, selection.bounds(for: page)] {
                    #expect(expected.contains(box))
                    #expect(box.width > placed.width * 0.6)
                    #expect(abs(box.maxX - placed.maxX) < 2)
                }
            }
            let phrase = try await ReadrPDFNativeFind.matches(
                document: fixture.document, query: "ומקור דברי רבינו", mode: searchMode)
            #expect(phrase.map(\.rawText) == ["ומקור דברי רבינו"])
        }
    }
}

private typealias Columns = ReadrPDFTestColumns

/// In-memory version of scripts/make-asufot-hebrew-pdf.swift. CI needs exact run
/// boundaries, coordinates and both drawing orders, unavailable in a real book.
@MainActor
struct ReadrPDFTestColumns {
    static let right = [
        "ולעמול ולתקן כמה ימים בכמה פעמים, אלא",
        "הששי כולל הכל ומתקן הכל והבן. עוד טעם",
        "נוסף, היות הששי רומז ליסוד, וזה עיקר וכל",
        "ענין הגלות והגאולה תלוי בו, כי הוא נקרא",
        "גואל (זוה״ק ח״ב קטו:) והיות הלימוד דוקא",
        "בלילה, הוא מטעם שהשכינה שולטת בלילה",
        "משקה של הפרי עצמו. ע״ש. ואין דבריו",
        "מוכרחים, והעיקר כמו שהבאנו מהא״ר"
    ]
    static let left = [
        "בלילה, דבר כפי עניינו. וכן אמרו רבותינו",
        "בפרקי דרבי אליעזר (פרק מו) וכו׳. עכ״ל.",
        "ומקור דברי רבינו האר״י ז״ל הוא בשער",
        "המצות (פר׳ ואתחנן דל״ה ע״ב) וז״ל: ובליל",
        "ששי תקרא כ״ו פסוקים מן הפרשה עצמה,",
        "אותם שאחרי כ״ו פסוקים ראשונים. אבל",
        "והרא״ש סוברים כן. ע״ש. ומיהו יש לעשות",
        "כמו שכתב מרן, שמערבו מעט מעט, שלא"
    ]

    let document: PDFDocument
    let wordBounds: [String: CGRect]

    init(mode: String) throws {
        let font = try #require(UIFont(name: "ArialMT", size: 12))
        let small = try #require(UIFont(name: "ArialMT", size: 9))
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        let box = CGRect(x: 0, y: 0, width: 480, height: 680)
        var bounds: [String: CGRect] = [:]
        let data = UIGraphicsPDFRenderer(bounds: box).pdfData { renderer in
            renderer.beginPage()
            let context = renderer.cgContext
            context.translateBy(x: 0, y: box.height)
            context.scaleBy(x: 1, y: -1)
            func column(_ lines: [String], left: CGFloat, right: CGFloat) {
                for (row, text) in lines.enumerated() {
                    let y = 600 - CGFloat(row) * 16
                    var inParentheses = false
                    let runs = text.split(separator: " ").map { word -> (String, CTLine, CGRect) in
                        if word.hasPrefix("(") { inParentheses = true }
                        let attributes: [NSAttributedString.Key: Any] = [
                            .font: inParentheses ? small : font, .paragraphStyle: style
                        ]
                        if word.contains(")") { inParentheses = false }
                        let attributed = NSAttributedString(string: String(word), attributes: attributes)
                        let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)
                        var ascent: CGFloat = 0, descent: CGFloat = 0
                        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
                        return (String(word), line, CGRect(x: 0, y: y - descent, width: width, height: ascent + descent))
                    }
                    let gap = (right - left - runs.reduce(0) { $0 + $1.2.width }) / CGFloat(runs.count - 1)
                    var x = right
                    var placed: [(CTLine, CGFloat)] = []
                    for (word, line, rect) in runs {
                        x -= rect.width
                        bounds[word] = rect.offsetBy(dx: x, dy: 0)
                        placed.append((line, x))
                        x -= gap
                    }
                    if mode == "visual" { placed.reverse() }
                    for (line, origin) in placed {
                        context.textMatrix = .identity
                        context.textPosition = CGPoint(x: origin, y: y)
                        CTLineDraw(line, context)
                    }
                }
            }
            column(Self.right, left: 250, right: 428)
            column(Self.left, left: 50, right: 228)
        }
        document = try #require(PDFDocument(data: data))
        wordBounds = bounds
    }
}
#endif
