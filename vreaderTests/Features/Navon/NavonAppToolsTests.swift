import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import NookKit
import NookReaderUI
import PDFKit
import SwiftData
import Synchronization
import Testing
@testable import vreader

/// The app's real tools, stores and document providers behind the Hanlin contribution.
/// No model is involved: these prove what a tool call does, not what a model says.
@MainActor
private struct NavonBookFixture {
    let library: PersistenceActor
    let reader: ReaderAICoordinator
    let registry: AIDocumentProviderRegistry
    let provider: any AIDocumentProvider
    let fingerprint: DocumentFingerprint

    var runner: NavonToolRunner { NavonToolRunner(reader: reader, provider: provider, library: library) }

    init(_ format: BookFormat, digit: Character = "a", title: String = "ספר לדוגמה",
         make: (DocumentFingerprint) throws -> any AIDocumentProvider) async throws {
        fingerprint = try #require(DocumentFingerprint.validated(
            contentSHA256: String(repeating: String(digit), count: 64), fileByteCount: 321, format: format))
        let schema = Schema(SchemaV10.models)
        library = PersistenceActor(modelContainer: try ModelContainer(
            for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]))
        _ = try await library.insertBook(BookRecord(
            fingerprintKey: fingerprint.canonicalKey, title: title, author: nil, coverImagePath: nil,
            fingerprint: fingerprint, provenance: .init(source: .shareSheet, importedAt: .now, originalURLBookmarkData: nil),
            detectedEncoding: nil, addedAt: .now))
        registry = AIDocumentProviderRegistry(notificationCenter: NotificationCenter())
        reader = ReaderAICoordinator(fallbackTitle: title, bookFormat: format,
                                     fingerprintKey: fingerprint.canonicalKey, documentProviderResolver: registry)
        provider = try make(fingerprint)
        registry.attach(provider, for: reader.documentSessionID)
    }

    static func text(_ body: String, offset: Int, format: BookFormat = .txt) async throws -> Self {
        try await Self(format) { fingerprint in
            let locator = try #require(Locator.validated(bookFingerprint: fingerprint, charOffsetUTF16: offset))
            return format == .md
                ? AIMarkdownDocumentProvider(fingerprint: fingerprint, renderedText: body, currentLocator: locator)
                : AITXTDocumentProvider(fingerprint: fingerprint, text: body, currentLocator: locator)
        }
    }

    func run(_ action: NavonAppAction, _ input: [String: JSONValue] = [:], call: String = UUID().uuidString)
        async throws -> ToolResult {
        try await runner.run(action, input: .object(input), context: .init(toolCallID: call, turnID: "turn"))
    }
}

@MainActor
private final class NavonEPUBFacade: AIReadiumPublicationFacading {
    let currentLocator: Locator?
    let items: [AIReadiumResource]
    init(current: Locator?, items: [AIReadiumResource]) {
        currentLocator = current
        self.items = items
    }
    func resources() async throws -> [AIReadiumResource] { items }
}

/// Stands in for the live Kindle page: plain sections, and a CFI for each occurrence.
@MainActor
private final class NavonKindlePage: AIFoliateBookReading {
    let sections: [String]
    private(set) var loaded: [[Int]] = []
    init(_ sections: [String]) { self.sections = sections }

    func sectionTexts(_ indexes: [Int]) async throws -> [AIFoliateSectionText] {
        loaded.append(indexes)
        return indexes.map { .init(index: $0, cfi: "epubcfi(/6/\(($0 + 1) * 2))", text: sections[$0]) }
    }

    func matches(_ query: String, exact: Bool, lastSection: Int?, limit: Int) async throws -> [AIFoliateMatch] {
        var found: [AIFoliateMatch] = []
        for index in 0...(lastSection ?? sections.count - 1) {
            for (n, _) in sections[index].ranges(of: query).enumerated() {
                found.append(.init(sectionIndex: index, cfi: "epubcfi(/6/\((index + 1) * 2)!/4/2,/1:\(n),/1:\(n + 1))",
                                   before: "", match: query, after: ""))
            }
        }
        return Array(found.prefix(limit))
    }
}

@Suite("Navon Kindle books")
@MainActor
struct NavonKindleTests {
    private func open(_ page: NavonKindlePage, at index: Int) async throws -> NavonBookFixture {
        try await NavonBookFixture(.azw3) { fingerprint in
            let provider = AILegacyDocumentProvider(fingerprint: fingerprint, currentSection: .init(
                sectionIndex: index, href: nil, title: nil, text: page.sections[index],
                locator: try #require(Locator.validated(bookFingerprint: fingerprint, cfi: "epubcfi(/6/2)")),
                mappingPrecision: .approximate))
            provider.book = page
            return provider
        }
    }

    @Test func searchStopsAtTheSectionBeingRead() async throws {
        let page = NavonKindlePage(["שבת אחת", "שבת שנייה", "שבת בסוף הסיפור"])
        let book = try await open(page, at: 1)
        let result = try await book.run(.searchBook, ["query": .string("שבת")])
        // The places are JSON inside JSON, so read them as such rather than by their escaped text.
        let rows = try JSONDecoder().decode([[String: String]].self, from: Data(result.content.utf8))
        let places = try rows.map { row in
            try JSONDecoder().decode(Locator.self, from: Data(try #require(row["locator_json"]).utf8))
        }
        let sections = places.compactMap { $0.cfi?.prefix(while: { $0 != "!" }) }
        #expect(sections == ["epubcfi(/6/2", "epubcfi(/6/4"], "nothing past the section being read")
        #expect(rows.allSatisfy { !($0["text"] ?? "").contains("הסיפור") })
    }

    @Test func aHighlightKeepsTheReadersOwnAnchor() async throws {
        let page = NavonKindlePage(["מילה", "מילה יחידה כאן"])
        let book = try await open(page, at: 1)
        #expect(try await !book.run(.addHighlight, ["text": .string("יחידה"), "color": .string("blue")]).isError)
        let saved = try #require(try await book.library.fetchHighlights(forBookWithKey: book.fingerprint.canonicalKey).first)
        let cfi = try #require(FoliateHighlightJSBridge.cfi(from: saved.anchor))
        #expect(cfi.hasPrefix("epubcfi(/6/4!") && saved.locator.cfi == cfi)
        #expect(saved.selectedText == "יחידה" && saved.color == "blue")
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await book.run(.addHighlight, ["text": .string("אינן בספר")])
        }
    }

    @Test func repeatedWordsNeedAPlace() {
        func match(_ index: Int, _ cfi: String) -> AIFoliateMatch {
            .init(sectionIndex: index, cfi: cfi, before: "", match: "א", after: "")
        }
        let all = [match(0, "a"), match(1, "b"), match(1, "c")]
        #expect(NavonToolRunner.kindleMatch(all, at: nil) { $0.sectionIndex == 1 } == nil)
        #expect(NavonToolRunner.kindleMatch(all, at: nil) { $0.sectionIndex == 0 }?.cfi == "a")
        #expect(NavonToolRunner.kindleMatch(all, at: "c") { $0.sectionIndex == 0 }?.cfi == "c")
    }

    @Test func onlyFinishedSectionsCountAsRead() async throws {
        let page = NavonKindlePage(["ראשון", "שני", "שלישי", "רביעי"])
        let book = try await open(page, at: 2)
        let chunks = try await book.provider.chunks()
        #expect(chunks.map(\.text) == ["ראשון", "שני", "שלישי"])
        _ = try await book.provider.chunks()
        #expect(page.loaded == [[0, 1]], "earlier sections are read from the page once")
        let read = NavonReaderTools.finishedSections(chunks, before: 2, maxUTF16: 1_000)
        #expect(read.text == "ראשון\n\nשני" && read.sourceChunks.count == 2)
        #expect(NavonReaderTools.finishedSections(chunks, before: 2, maxUTF16: 2).text == "ני")
        #expect(NavonReaderTools.finishedSections(chunks, before: 0, maxUTF16: 1_000).text.isEmpty)
    }
}

@Suite("Navon app tool declarations")
struct NavonAppDeclarationTests {
    @Test func aliasesSchemasAndTitlesAreComplete() throws {
        let aliases = NavonAppAction.allCases.map(\.rawValue) + NavonReadAction.allCases.map(\.rawValue)
        #expect(Set(aliases).count == aliases.count)
        for action in NavonAppAction.allCases {
            let schema = try #require(JSONSerialization.jsonObject(with: action.schema) as? [String: Any])
            #expect(schema["additionalProperties"] as? Bool == false)
            #expect(!action.titles.0.isEmpty && !action.titles.1.isEmpty)
            #expect(action.titles.0 != action.titles.1, "\(action.rawValue) has no Hebrew title")
        }
    }

    @Test func everyToolAsksAndEveryDeletionAsksAgain() throws {
        for action in NavonAppAction.allCases {
            #expect(action.approval.requiresConsent(arguments: .object([:]), risk: action.risk))
            #expect((action.effect == .delete) == (action.deletedRecordParameter != nil))
            #expect((action.risk == .destructive) == (action.effect == .delete))
            if let parameter = action.deletedRecordParameter {
                #expect(action.approval.scopeParameters == [parameter])
                let schema = try #require(JSONSerialization.jsonObject(with: action.schema) as? [String: Any])
                #expect((schema["required"] as? [String])?.contains(parameter) == true)
            }
        }
    }

    @Test func everyAddressAsksAgain() {
        let fetching = NavonAppAction.allCases.filter { $0.fetchedParameter != nil }
        #expect(Set(fetching) == [.saveArticle, .followFeed, .importAddress, .importAttachment,
                                  .addHebrewBook, .browseCatalog, .addCatalogItem])
        for action in fetching {
            #expect(action.approval.scopeParameters == [action.fetchedParameter])
            #expect(action.categories.contains(.externalNetwork) == (action != .importAttachment))
        }
    }

    @Test func onlyAnExplicitDenialHidesATool() {
        let defaults = AIAgentPreferences.default
        #expect(NavonAppAction.section.allowed(defaults, library: true, reader: true))
        #expect(NavonAppAction.readBook.allowed(defaults, library: true, reader: false))
        #expect(!NavonAppAction.readBook.allowed(defaults, library: true, reader: true))
        #expect(!NavonAppAction.createNote.allowed(defaults, library: false, reader: true))
        var denied = defaults
        denied.setDecision(.deny, for: .navigateReader)
        denied.setDecision(.deny, for: .removeData)
        #expect(!NavonAppAction.openBook.allowed(denied, library: true, reader: false))
        #expect(!NavonAppAction.deleteNote.allowed(denied, library: true, reader: true))
        #expect(NavonAppAction.createNote.allowed(denied, library: true, reader: true))
    }

    @Test func publicationFailsClosedOnAnUnreadablePolicy() {
        let store = MockPreferenceStore()
        #expect(NavonAppAction.section.allowsPublication(library: true, reader: true, store: store))
        store.setRaw("corrupt", forKey: AIAgentPreferencesStore.defaultStorageKey)
        #expect(!NavonAppAction.section.allowsPublication(library: true, reader: true, store: store))
    }

    @Test func enginesOfferOnlyWhatTheyCanSupply() {
        #expect(NavonAppAction.pdfPage.supports(.pdf) && !NavonAppAction.pdfPage.supports(.epub))
        #expect(!NavonAppAction.searchBookMeaning.supports(.azw3) && NavonAppAction.searchBookMeaning.supports(.txt))
        for format in [BookFormat.epub, .pdf, .txt, .md, .azw3] {
            #expect(NavonAppAction.section.supports(format) && NavonAppAction.createNote.supports(format))
        }
    }
}

@Suite("Hanlin-approved tool gate")
@MainActor
struct NavonApprovedGateTests {
    private func context(_ category: AIToolPermissionCategory) -> AIToolAuthorizationContext {
        AIAgentToolAuthorization.context(toolName: "t", action: "a", category: category)
    }

    @Test func approvalCoversOnlyItsOwnCategories() async {
        let store = InMemoryAIAgentPreferencesStore()
        let gate = NavonToolRunner.gate([.removeData], store: store)
        #expect(await gate.authorize(context(.removeData)) == .allowed)
        #expect(await gate.authorize(context(.writeAnnotations)) == .approvalUnavailable)
        await store.setDecision(.deny, for: .removeData)
        #expect(await gate.authorize(context(.removeData)) == .denied)
    }

    @Test func theOpenSectionIsReleasedAndLaterSectionsAreNot() async {
        let book = WI6Fixtures.fingerprint(format: .epub)
        let open = WI6Fixtures.chunk(fingerprint: book, id: "one", index: 1, text: "פתוח", href: "1.xhtml", local: 0..<4)
        let later = WI6Fixtures.chunk(fingerprint: book, id: "two", index: 2, text: "אחר", href: "2.xhtml", local: 0..<3)
        let boundary = AIReadSoFarBoundary(locator: open.locator, sourceUnitID: "one", sourceUnitIndex: 1, localOffsetUTF16: nil)
        let approved = NavonToolRunner.gate([.readCurrentBook], store: InMemoryAIAgentPreferencesStore())
        #expect(await approved.authorizeReadAhead(candidate: open, boundary: boundary, context: context(.readAhead)) == .allowed)
        #expect(await approved.authorizeReadAhead(candidate: later, boundary: boundary, context: context(.readAhead)) == .denied)
        let unapproved = AIAgentToolExecutionGate.productionUnavailable(preferencesStore: InMemoryAIAgentPreferencesStore())
        #expect(await unapproved.authorizeReadAhead(candidate: open, boundary: boundary, context: context(.readAhead)) == .denied)
    }
}

@Suite("Navon tools in every reader engine")
@MainActor
struct NavonEngineToolTests {
    @Test(arguments: [BookFormat.txt, .md]) func textBooksStopAtTheReadersPlace(_ format: BookFormat) async throws {
        let body = "בראשית ברא אלהים את השמים ואת הארץ"
        let read = (body as NSString).range(of: " את השמים").location
        let book = try await NavonBookFixture.text(body, offset: read, format: format)
        let result = try await book.run(.section)
        #expect(!result.isError)
        #expect(result.content.contains("בראשית ברא אלהים"))
        #expect(!result.content.contains("הארץ"))
        let location = try await book.run(.location)
        #expect(location.content.contains("ספר לדוגמה") && location.content.contains("locatorJSON"))
    }

    @Test func epubReadsTheOpenChapterOnly() async throws {
        let book = try await NavonBookFixture(.epub) { fingerprint in
            func item(_ index: Int, _ text: String) throws -> AIReadiumResource {
                let href = "\(index).xhtml"
                return AIReadiumResource(href: href, sourceUnitIndex: index, title: "פרק \(index)", text: text,
                    locator: try #require(Locator.validated(bookFingerprint: fingerprint, href: href, progression: 0)))
            }
            let current = try #require(Locator.validated(bookFingerprint: fingerprint, href: "1.xhtml", progression: 0.2))
            return AIReadiumDocumentProvider(fingerprint: fingerprint, facade: NavonEPUBFacade(
                current: current, items: [try item(1, "תוכן הפרק הפתוח"), try item(2, "סוף הסיפור")]))
        }
        let result = try await book.run(.chapter)
        #expect(result.content.contains("תוכן הפרק הפתוח"))
        #expect(!result.content.contains("סוף הסיפור"))
    }

    @Test func kindleReadsItsLiveSection() async throws {
        let book = try await NavonBookFixture(.azw3) { fingerprint in
            AILegacyDocumentProvider(fingerprint: fingerprint, currentSection: .init(
                sectionIndex: 3, href: nil, title: "פרק", text: "טקסט מקינדל",
                locator: try #require(Locator.validated(bookFingerprint: fingerprint, cfi: "epubcfi(/6/2)")),
                mappingPrecision: .approximate))
        }
        #expect(try await book.run(.section).content.contains("טקסט מקינדל"))
    }

    @Test func pdfPagesAheadStayClosed() async throws {
        let document = PDFDocument()
        document.insert(PDFPage(), at: 0)
        document.insert(PDFPage(), at: 1)
        let view = PDFView()
        view.document = document
        defer { view.document = nil }
        let book = try await NavonBookFixture(.pdf) {
            AIPDFDocumentProvider(fingerprint: $0, facade: AIPDFKitDocumentFacade(
                document: document, pdfView: view, currentPageIndexProvider: { 0 }))
        }
        await #expect(throws: NavonToolRunner.Failure.self) { try await book.run(.pdfPage, ["page": .number(2)]) }
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await NavonBookFixture.text("טקסט", offset: 0).run(.pdfPage, ["page": .number(1)])
        }
    }

    @Test func aMoveInvalidatesAReadInEveryLiveEngine() async throws {
        let text = try await NavonBookFixture.text("אחת שתיים שלוש", offset: 3)
        let provider = try #require(text.provider as? AITXTDocumentProvider)
        let check = try AIDocumentProviderRegistry.readerDeliveryCheck(reader: text.reader, provider: provider) {}
        try check()
        let start = provider.exactCurrentLocator
        provider.updateCurrentLocator(try #require(Locator.validated(bookFingerprint: text.fingerprint, charOffsetUTF16: 8)))
        provider.updateCurrentLocator(start)
        #expect(throws: AIDocumentProviderError.self) { try check() }

        let kindle = try await NavonBookFixture(.azw3) { fingerprint in
            AILegacyDocumentProvider(fingerprint: fingerprint, currentSection: .init(
                sectionIndex: 0, href: nil, title: nil, text: "א",
                locator: try #require(Locator.validated(bookFingerprint: fingerprint, cfi: "epubcfi(/6/2)")),
                mappingPrecision: .approximate))
        }
        let section = try #require(kindle.provider as? AILegacyDocumentProvider)
        let held = try AIDocumentProviderRegistry.readerDeliveryCheck(reader: kindle.reader, provider: section) {}
        try held()
        section.updateCurrentSection(nil)
        #expect(throws: AIDocumentProviderError.self) { try held() }
    }

    @Test func aDetachedBookAnswersNothing() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 4)
        let session = book.reader.documentSessionID
        book.registry.detach(try #require(book.registry.currentRegistration(for: session)))
        #expect(try await book.run(.section).isError)
        #expect(try await book.run(.createNote, ["content": .string("הערה")]).isError)
        #expect(try await book.library.fetchAnnotations(forBookWithKey: book.fingerprint.canonicalKey).isEmpty)
    }
}

@Suite("Navon note, highlight and bookmark tools")
@MainActor
struct NavonAnnotationToolTests {
    @Test func aRepeatedCallWritesOnce() async throws {
        let book = try await NavonBookFixture.text("טקסט קצר", offset: 4)
        let first = try await book.run(.createNote, ["content": .string("הערה בעברית")], call: "same")
        let second = try await book.run(.createNote, ["content": .string("הערה בעברית")], call: "same")
        #expect(!first.isError && first.content == second.content)
        let notes = try await book.library.fetchAnnotations(forBookWithKey: book.fingerprint.canonicalKey)
        #expect(notes.map(\.content) == ["הערה בעברית"])
    }

    @Test func highlightsAnchorToTheExactHebrewWords() async throws {
        let body = "שלום עולם, זה טקסט"
        let book = try await NavonBookFixture.text(body, offset: 18)
        let result = try await book.run(.addHighlight, ["text": .string("עולם"), "color": .string("green")])
        #expect(!result.isError)
        let saved = try #require(try await book.library.fetchHighlights(forBookWithKey: book.fingerprint.canonicalKey).first)
        let range = (body as NSString).range(of: "עולם")
        #expect(saved.locator.charRangeStartUTF16 == range.location)
        #expect(saved.locator.charRangeEndUTF16 == range.location + range.length)
        #expect(saved.selectedText == "עולם" && saved.color == "green")
    }

    @Test func missingOrRepeatedWordsAreRefused() async throws {
        let book = try await NavonBookFixture.text("אור אור חושך", offset: 5)
        for words in ["אור", "ירח"] {
            await #expect(throws: NavonToolRunner.Failure.self) {
                try await book.run(.addHighlight, ["text": .string(words)])
            }
        }
        #expect(try await book.library.fetchHighlights(forBookWithKey: book.fingerprint.canonicalKey).isEmpty)
    }

    @Test func aNoteFromAnotherBookIsNotTouched() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 2)
        let missing = UUID().uuidString
        #expect(try await book.run(.deleteNote, ["note_id": .string(missing)]).isError)
        let created = try await book.run(.addBookmark, ["title": .string("כאן")])
        #expect(!created.isError)
        let mark = try #require(try await book.library.fetchBookmarks(forBookWithKey: book.fingerprint.canonicalKey).first)
        #expect(try await !book.run(.removeBookmark, ["bookmark_id": .string(mark.bookmarkId.uuidString)]).isError)
        #expect(try await book.library.fetchBookmarks(forBookWithKey: book.fingerprint.canonicalKey).isEmpty)
    }

    @Test func libraryToolsAnswerFromTheStore() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 2)
        _ = try await book.library.createCollection(name: "עיון")
        let runner = NavonToolRunner(reader: nil, provider: nil, library: book.library)
        let context = AIToolExecutionContext(toolCallID: "c", turnID: "t")
        #expect(try await runner.run(.collections, input: .object([:]), context: context).content.contains("עיון"))
        #expect(try await runner.run(.readingStats, input: .object([:]), context: context).content.contains("last7Days"))
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await runner.run(.section, input: .object([:]), context: context)
        }
    }
}

@MainActor
@Suite("Navon listening, appearance and collections")
struct NavonControlTests {
    @Test func appearanceChangesTheOpenReader() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        await #expect(throws: NavonToolRunner.Failure.self) { try await book.run(.appearance, ["theme": .string("dark")]) }
        let defaults = try #require(UserDefaults(suiteName: "NavonControlTests-\(UUID().uuidString)"))
        let settings = ReaderSettingsStore(defaults: defaults)
        book.reader.controls = .init(settings: settings, speech: TTSService(), preparation: ReadrNarrationStartCoordinator())
        #expect(try await !book.run(.appearance, ["theme": .string("dark"), "font_size": .number(22)]).isError)
        #expect(settings.theme == .dark && settings.typography.fontSize == 22)
        await #expect(throws: NavonToolRunner.Failure.self) { try await book.run(.appearance, ["font_size": .number(500)]) }
        #expect(settings.typography.fontSize == 22)
    }

    @Test func aSleepTimerNeedsSomethingPlaying() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        let settings = ReaderSettingsStore(defaults: try #require(UserDefaults(suiteName: "NavonControlTests-\(UUID().uuidString)")))
        book.reader.controls = .init(settings: settings, speech: TTSService(), preparation: ReadrNarrationStartCoordinator())
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await book.run(.readAloud, ["action": .string("sleep_timer"), "minutes": .number(10)])
        }
    }

    @Test func collectionsChangeOnceAndOnlyForAnExactBook() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        let add: [String: JSONValue] = ["title": .string("ספר לדוגמה"), "collection": .string("הלכה"), "change": .string("add")]
        #expect(try await !book.run(.changeCollection, add).isError)
        #expect(try await !book.run(.changeCollection, add).isError)
        #expect(try await book.library.fetchAllCollections().map(\.name) == ["הלכה"])
        #expect(try await book.library.fetchBooksInCollection(name: "הלכה") == [book.fingerprint.canonicalKey])
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await book.run(.changeCollection, ["title": .string("אחר"), "collection": .string("הלכה"), "change": .string("add")])
        }
        #expect(try await !book.run(.changeCollection, add.merging(["change": .string("remove")]) { $1 }).isError)
        #expect(try await book.library.fetchBooksInCollection(name: "הלכה").isEmpty)
    }
}

@MainActor
@Suite("Navon article tools")
struct NavonArticleToolTests {
    private func article(_ id: String, _ title: String, body: String = "", read: Bool = false, day: Double) throws -> Article {
        Article(id: id, feedID: "f", title: title, summary: "", bodyParagraphs: [body],
                publishedAt: Date(timeIntervalSince1970: day * 86_400), url: try #require(URL(string: "https://example.org/\(id)")),
                estimatedReadMinutes: 1, isRead: read, isStarred: false)
    }

    @Test func searchNeedsEveryWordAndPutsTheNewestFirst() throws {
        let all = [try article("1", "שבת בירושלים", day: 1), try article("2", "ירושלים", body: "הלכות שבת", read: true, day: 2),
                   try article("3", "אחר", day: 3)]
        #expect(NavonArticleTools.matching(all, query: "שבת ירושלים", unreadOnly: false).map(\.id) == ["2", "1"])
        #expect(NavonArticleTools.matching(all, query: "שבת", unreadOnly: true).map(\.id) == ["1"])
        #expect(NavonArticleTools.matching(all, query: "", unreadOnly: false, limit: 2).map(\.id) == ["3", "2"])
    }

    @Test(arguments: ["א", "שָּׁ"])
    func longArticlesContinueWithoutGapsWithinTheLimit(_ letter: String) throws {
        let text = String(repeating: letter, count: 9_000)
        var start = 0, seen = 0
        while seen < text.count {
            let page = NavonArticleTools.page(text, title: "כותרת", from: start)
            #expect(page.utf8.count < NavonToolRunner.maxBytes)
            seen += page.filter { String($0) == letter }.count
            guard let next = page.firstMatch(of: /start_char (\d+)/) else { break }
            start = try #require(Int(next.1))
            #expect(start == seen)
        }
        #expect(seen == text.count)
        #expect(NavonArticleTools.page(text, title: "כותרת", from: 9_000) == "There is no more text.")
    }

    @Test func htmlBecomesTextWithoutScripts() {
        let html = "<style>p{}</style><p>שלום &amp; ברכה</p><script>steal()</script><ul><li>א</li><li>ב</li></ul>"
        #expect(NavonArticleTools.plainText(html) == "שלום & ברכה\nא\nב")
    }

    @Test(arguments: ["file:///etc/passwd", "http://localhost/x", "http://127.0.0.1/", "http://[::1]/",
                      "http://printer.local/", "https://user:pass@example.org/", "not a url"])
    func onlyPublicWebAddresses(_ raw: String) {
        #expect(throws: NavonToolRunner.Failure.self) { try NavonArticleTools.webAddress(.object(["url": .string(raw)])) }
    }

    @Test func aWebAddressIsKeptExactly() throws {
        #expect(try NavonArticleTools.webAddress(.object(["url": .string("https://example.org/a?b=c")])) == "https://example.org/a?b=c")
    }
}

@MainActor
@Suite("Navon files and rules")
struct NavonFileToolTests {
    @Test func bothChatsOfferFilesAndRules() {
        for action in NavonAppAction.allCases where action.isAnywhere {
            #expect(action.allowed(.default, library: true, reader: true))
            #expect(action.allowed(.default, library: true, reader: false))
            #expect(!action.allowed(.default, library: false, reader: true))
        }
    }

    @Test func aRuleIsSavedOnceEditedAndDeleted() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        let input: [String: JSONValue] = ["find": .string("ה׳"), "replace_with": .string("השם"), "this_book_only": .bool(true)]
        #expect(try await !book.run(.saveRule, input).isError)
        #expect(try await !book.run(.saveRule, input).isError)
        let saved = await book.library.fetchAllBackupReplacementRules()
        #expect(saved.count == 1 && saved[0].scopeKey == book.fingerprint.canonicalKey && saved[0].enabled)
        let id = JSONValue.string(saved[0].ruleId.uuidString)
        #expect(try await !book.run(.saveRule, ["rule_id": id, "enabled": .bool(false)]).isError)
        let edited = await book.library.fetchAllBackupReplacementRules()
        #expect(edited.count == 1 && !edited[0].enabled && edited[0].pattern == "ה׳" && edited[0].replacement == "השם")
        #expect(try await !book.run(.deleteRule, ["rule_id": id]).isError)
        #expect(await book.library.fetchAllBackupReplacementRules().isEmpty)
        await #expect(throws: NavonToolRunner.Failure.self) { try await book.run(.deleteRule, ["rule_id": id]) }
    }

    @Test func anInvalidExpressionIsRefused() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await book.run(.saveRule, ["find": .string("("), "regular_expression": .bool(true)])
        }
        #expect(await book.library.fetchAllBackupReplacementRules().isEmpty)
    }

    @Test func onlyAFileAttachedToThisChatIsTaken() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await book.run(.importAttachment, ["file_name": .string("a.epub")])
        }
        let runner = NavonToolRunner(reader: book.reader, provider: book.provider, library: book.library,
                                     attachments: { [URL(filePath: "/tmp/photo.png")] })
        for name in ["a.epub", "photo.png"] {
            await #expect(throws: NavonToolRunner.Failure.self) {
                try await runner.run(.importAttachment, input: .object(["file_name": .string(name)]),
                                     context: .init(toolCallID: "c", turnID: "t"))
            }
        }
    }

    @Test func aDownloadIsNamedByWhatItIs() throws {
        let url = try #require(URL(string: "https://example.org/get?id=5"))
        #expect(NavonFileTools.bookName(suggested: "ספר.pdf", mimeType: nil, url: url) == "ספר.pdf")
        #expect(NavonFileTools.bookName(suggested: "get", mimeType: "application/epub+zip", url: url) == "get.epub")
        #expect(NavonFileTools.bookName(suggested: "get.html", mimeType: "text/html", url: url) == nil)
        let file = try NavonFileTools.temporaryFile(named: "../../etc/x.pdf")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        #expect(file.deletingLastPathComponent().lastPathComponent.hasPrefix("assistant-"))
    }

    @Test func aSlowDownloadIsReportedAndNeverStartedTwice() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        let downloads = NavonDownloads(patience: .milliseconds(200))
        let (gate, open) = AsyncStream<Void>.makeStream()
        let started = Mutex(0)
        let fetch: @Sendable () async throws -> URL = {
            started.withLock { $0 += 1 }
            for await _ in gate { break }
            throw NavonToolRunner.Failure.message("refused")
        }
        for _ in 0..<2 {
            let waiting = await downloads.add(key: "k", title: nil, library: book.library, fetch: fetch)
            #expect(!waiting.isError && waiting.content.contains("still being fetched"))
        }
        open.yield()
        let result = await downloads.add(key: "k", title: nil, library: book.library, fetch: fetch)
        #expect(result.isError && result.content == "refused")
        #expect(started.withLock { $0 } == 1)
    }
}

@MainActor
@Suite("Navon catalog tools")
struct NavonCatalogToolTests {
    private func link(_ rel: String, _ href: String, _ type: String?) -> OPDSLink {
        OPDSLink(rel: "http://opds-spec.org/acquisition" + rel, href: href, type: type, title: nil)
    }

    @Test func onlyAFreeFileTheImporterTakesIsOffered() throws {
        let base = URL(string: "https://books.example.org/feed")
        func entry(_ links: [OPDSLink]) -> OPDSEntry {
            OPDSEntry(title: "ספר", id: "1", author: nil, summary: nil, updated: nil, links: links)
        }
        let both = entry([link("", "a.pdf", "application/pdf"), link("/open-access", "a.epub", "application/epub+zip")])
        #expect(NavonCatalogTools.book(in: both, base: base)?.url.absoluteString == "https://books.example.org/a.epub")
        #expect(NavonCatalogTools.book(in: entry([link("/buy", "a.epub", "application/epub+zip")]), base: base) == nil)
        #expect(NavonCatalogTools.book(in: entry([link("", "file:///a.epub", "application/epub+zip")]), base: base) == nil)
    }

    @Test func aCatalogsPasswordStaysOnItsSite() throws {
        let catalog = OPDSSavedCatalog(name: "c", url: "https://books.example.org/opds", username: "u", password: "p")
        func sent(_ address: String) throws -> Bool {
            NavonCatalogTools.credentials(for: try #require(URL(string: address)), of: catalog) != nil
        }
        #expect(try sent("https://books.example.org/a.epub"))
        #expect(try !sent("https://cdn.example.net/a.epub"))
        #expect(try !sent("http://books.example.org/a.epub"))
    }

    @Test func onlyItemsThisChatWasShownCanBeOpened() async throws {
        let book = try await NavonBookFixture.text("טקסט", offset: 0)
        let session = NavonCatalogSession()
        let tools = NavonCatalogTools(library: book.library, session: session, loadCatalogs: { [] })
        let id = session.remember(.folder(try #require(URL(string: "https://example.org/"))), title: "מדף", catalog: "one")
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await tools.browse(.object(["catalog_id": .string("two"), "item_id": .string(id)]))
        }
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await tools.add(.object(["item_id": .string(UUID().uuidString), "title": .string("מדף")]))
        }
        await #expect(throws: NavonToolRunner.Failure.self) {
            try await tools.add(.object(["item_id": .string(id), "title": .string("שם אחר")]))
        }
    }
}

@MainActor
@Suite("Article translation setup")
struct NavonArticleSetupTests {
    @Test func articlesOpenTheAssistantsOwnSetup() {
        defer { ArticleModel.install(nil); ArticleModelSetup.view = nil }
        ArticleModelSetup.view = nil
        NavonTextService.installForArticles()
        #expect(ArticleModelSetup.view != nil)
    }
}

@MainActor
@Suite("Navon online books")
struct NavonOnlineBookTests {
    private static func chapter(_ start: Int, _ text: String) -> OnlineBookChapterText {
        .init(title: "פרק \(start)", url: "https://example.org/\(start)", startUTF16: start, text: text)
    }

    private let stored = [chapter(0, "פרק ראשון"), chapter(1_000, "פרק שני"), chapter(2_000, "סוף הסיפור")]

    private func open(at index: Int, readsAhead: Bool = false) async throws -> NavonBookFixture {
        let stored = stored
        return try await NavonBookFixture(.txt) { fingerprint in
            let provider = AIOnlineBookDocumentProvider(
                fingerprint: fingerprint, current: { (stored[index], 3) }, stored: { stored },
                readsAhead: { readsAhead })
            provider.updateCurrentLocator(try #require(Locator.validated(
                bookFingerprint: fingerprint, charOffsetUTF16: stored[index].startUTF16 + 3)))
            return provider
        }
    }

    @Test func laterChaptersStayOutUnlessReadingAheadIsAllowed() async throws {
        #expect(try await open(at: 1).provider.chunks().map(\.text) == ["פרק ראשון", "פרק שני"])
        #expect(try await open(at: 1, readsAhead: true).provider.chunks().count == 3)
    }

    @Test func theChapterOnScreenIsTheSectionAndItsPlaceIsExact() async throws {
        let book = try await open(at: 1)
        let snapshot = try await book.provider.snapshot()
        #expect(snapshot.currentSectionChunks.map(\.text) == ["פרק שני"])
        #expect(snapshot.currentLocator?.charOffsetUTF16 == 1_003)
        #expect(snapshot.readSoFarBoundary.globalOffsetUTF16 == 1_003 && snapshot.exactMappingAvailable)
        let chapter = try await book.run(.chapter)
        // Up to the reader's place, three letters in, and nothing after it.
        #expect(chapter.content.contains("פרק") && !chapter.content.contains("שני"))
        #expect(!chapter.content.contains("סוף הסיפור"))
    }

    @Test func aMoveWithdrawsAReadInProgress() async throws {
        let book = try await open(at: 1)
        let provider = try #require(book.provider as? AIOnlineBookDocumentProvider)
        let check = try AIDocumentProviderRegistry.readerDeliveryCheck(reader: book.reader, provider: provider) {}
        try check()
        provider.updateCurrentLocator(try #require(Locator.validated(bookFingerprint: book.fingerprint, charOffsetUTF16: 1_010)))
        #expect(throws: AIDocumentProviderError.self) { try check() }
    }
}
