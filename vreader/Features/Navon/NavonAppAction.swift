import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// The app's existing tools offered to a Hanlin conversation, beside `NavonReadAction`.
/// Hanlin owns the model loop, the approval prompt and the remembered permissions.
enum NavonAppAction: String, CaseIterable {
    // The open book
    case location = "asufot_current_location"
    case section = "asufot_read_current_section"
    case chapter = "asufot_read_current_chapter"
    case searchBook = "asufot_search_this_book"
    case searchBookMeaning = "asufot_search_this_book_by_meaning"
    case pdfPage = "asufot_read_pdf_page"
    case openPlace = "asufot_open_place"
    case createNote = "asufot_create_note"
    case editNote = "asufot_edit_note"
    case deleteNote = "asufot_delete_note"
    case addHighlight = "asufot_add_highlight"
    case updateHighlight = "asufot_update_highlight"
    case removeHighlight = "asufot_remove_highlight"
    case addBookmark = "asufot_add_bookmark"
    case renameBookmark = "asufot_rename_bookmark"
    case removeBookmark = "asufot_remove_bookmark"
    case readAloud = "asufot_read_aloud"
    case appearance = "asufot_change_reading_appearance"
    // The library
    case readBook = "asufot_read_library_book"
    case openBook = "asufot_open_library_book"
    case searchLibraryMeaning = "asufot_search_library_by_meaning"
    case collections = "asufot_list_collections"
    case readingStats = "asufot_reading_stats"
    case changeCollection = "asufot_change_collection"
    case searchHebrewBooks = "asufot_search_hebrewbooks"
    case addHebrewBook = "asufot_add_hebrewbook"
    case listCatalogs = "asufot_list_catalogs"
    case browseCatalog = "asufot_browse_catalog"
    case addCatalogItem = "asufot_add_catalog_item"
    // Articles
    case searchArticles = "asufot_search_articles"
    case readArticle = "asufot_read_article"
    case markArticle = "asufot_mark_article"
    case saveArticle = "asufot_save_article"
    case followFeed = "asufot_follow_feed"
    // Either chat
    case importAttachment = "asufot_import_attachment"
    case importAddress = "asufot_import_from_address"
    case shareBook = "asufot_share_book"
    case exportNotes = "asufot_export_notes"
    case listRules = "asufot_list_replacement_rules"
    case saveRule = "asufot_save_replacement_rule"
    case deleteRule = "asufot_delete_replacement_rule"

    enum Effect { case read, navigate, change, delete }

    var effect: Effect {
        switch self {
        case .openPlace, .openBook, .readAloud, .shareBook, .exportNotes: .navigate
        case .createNote, .editNote, .addHighlight, .updateHighlight, .addBookmark, .renameBookmark,
             .appearance, .changeCollection, .markArticle, .saveArticle, .followFeed,
             .addHebrewBook, .addCatalogItem, .importAttachment, .importAddress, .saveRule: .change
        case .deleteNote, .removeHighlight, .removeBookmark, .deleteRule: .delete
        default: .read
        }
    }

    /// Tools for the library chat. The rest belong to the reader that opened the chat.
    var isLibrary: Bool {
        switch self {
        case .readBook, .openBook, .searchLibraryMeaning, .collections, .readingStats, .changeCollection,
             .searchHebrewBooks, .searchArticles, .readArticle, .markArticle, .saveArticle, .followFeed,
             .addHebrewBook, .listCatalogs, .browseCatalog, .addCatalogItem: true
        default: false
        }
    }

    /// Tools that serve both the library chat and a reader's chat.
    var isAnywhere: Bool {
        switch self {
        case .importAttachment, .importAddress, .shareBook, .exportNotes, .listRules, .saveRule, .deleteRule: true
        default: false
        }
    }

    /// Every category the app's own policy checks for this action.
    var categories: Set<AIToolPermissionCategory> {
        switch self {
        case .openPlace, .readAloud, .appearance: [.navigateReader]
        case .createNote, .addHighlight, .addBookmark: [.writeAnnotations]
        case .editNote, .updateHighlight, .renameBookmark: [.modifyAnnotations]
        case .deleteNote, .removeHighlight, .removeBookmark, .deleteRule: [.removeData]
        case .openBook: [.readOtherBooks, .navigateReader]
        case .saveArticle, .followFeed, .addHebrewBook, .browseCatalog, .addCatalogItem, .importAddress:
            [.readOtherBooks, .externalNetwork]
        case .readBook, .searchLibraryMeaning, .collections, .readingStats, .changeCollection,
             .searchHebrewBooks, .searchArticles, .readArticle, .markArticle, .listCatalogs,
             .importAttachment, .shareBook, .exportNotes, .listRules, .saveRule: [.readOtherBooks]
        default: [.readCurrentBook]
        }
    }

    // MARK: Hanlin descriptor

    var writeGuarantee: HanlinHostWriteGuarantee {
        effect == .change || effect == .delete ? .hostManagedMutation : .readOnly
    }

    var risk: HanlinRiskLevel {
        switch effect {
        case .read: .sensitiveRead
        case .navigate: .read
        case .change: .write
        case .delete: .destructive
        }
    }

    /// Hanlin remembers an approval per scope. A deletion's scope names the record and a
    /// download's names what is fetched, so an approval never covers a second one.
    var approval: HanlinToolApprovalDescriptor {
        HanlinToolApprovalDescriptor(scopeParameters: (deletedRecordParameter ?? fetchedParameter).map { [$0] } ?? [])
    }

    var fetchedParameter: String? {
        switch self {
        case .saveArticle, .followFeed, .importAddress: "url"
        case .importAttachment: "file_name"
        case .addHebrewBook: "hebrewbooks_id"
        case .browseCatalog: "catalog_id"
        case .addCatalogItem: "item_id"
        default: nil
        }
    }

    var deletedRecordParameter: String? {
        switch self {
        case .deleteNote: "note_id"
        case .removeHighlight: "highlight_id"
        case .removeBookmark: "bookmark_id"
        case .deleteRule: "rule_id"
        default: nil
        }
    }

    var titleKey: String {
        switch self {
        case .location: "Show where you are in this book"
        case .section: "Read around your place, including text just ahead"
        case .chapter: "Read the current chapter, including its unread part"
        case .searchBook: "Search this book"
        case .searchBookMeaning: "Search this book by meaning"
        case .pdfPage: "Read a PDF page, with text recognition for scans"
        case .openPlace: "Go to a place in this book"
        case .createNote: "Add a note at the current place"
        case .editNote: "Edit a note"
        case .deleteNote: "Delete a note"
        case .addHighlight: "Highlight a passage"
        case .updateHighlight: "Change a highlight"
        case .removeHighlight: "Delete a highlight"
        case .addBookmark: "Add a bookmark at the current place"
        case .renameBookmark: "Rename a bookmark"
        case .removeBookmark: "Delete a bookmark"
        case .readBook: "Read a book from the library"
        case .openBook: "Open a book from the library"
        case .searchLibraryMeaning: "Search the library by meaning"
        case .collections: "List the library’s collections"
        case .readingStats: "Read your reading time"
        case .readAloud: "Start or stop reading aloud"
        case .appearance: "Change the reading appearance"
        case .changeCollection: "Add a book to a collection or take it out"
        case .searchHebrewBooks: "Search the HebrewBooks catalog"
        case .searchArticles: "Search your articles"
        case .readArticle: "Read an article"
        case .markArticle: "Mark an article read or starred"
        case .saveArticle: "Save a web page to your articles"
        case .followFeed: "Follow a website’s articles"
        case .addHebrewBook: "Download a HebrewBooks book into the library"
        case .listCatalogs: "List your catalogs and book sources"
        case .browseCatalog: "Browse or search a catalog"
        case .addCatalogItem: "Download from a catalog into the library"
        case .importAttachment: "Add an attached file to the library"
        case .importAddress: "Download a book from a web address"
        case .shareBook: "Share a book’s file"
        case .exportNotes: "Export a book’s notes and highlights"
        case .listRules: "List your text replacement rules"
        case .saveRule: "Add or change a text replacement rule"
        case .deleteRule: "Delete a text replacement rule"
        }
    }

    var titles: (String, String) { NavonReadAction.catalogTitles(titleKey) }

    var schema: Data {
        let text = #""type":"string","minLength":1"#
        let id = #"{"type":"string","minLength":36,"maxLength":36}"#
        let place = #""citation":{"type":"string","minLength":36,"maxLength":36},"locator_json":{"type":"string","minLength":2,"maxLength":16384}"#
        let color = #""color":{"type":"string","enum":["yellow","green","blue","pink","purple"]}"#
        func object(_ properties: String = "", required: [String] = [], extra: String = "") -> Data {
            let names = required.map { "\"\($0)\"" }.joined(separator: ",")
            return Data("{\"type\":\"object\",\"properties\":{\(properties)},\"required\":[\(names)],\(extra)\"additionalProperties\":false}".utf8)
        }
        switch self {
        case .location, .section, .chapter, .collections, .listCatalogs, .listRules:
            return object()
        case .searchBook, .searchBookMeaning, .searchLibraryMeaning, .searchHebrewBooks:
            return object("\"query\":{\(text),\"maxLength\":256}", required: ["query"])
        case .pdfPage:
            return object(#""page":{"type":"integer","minimum":1}"#, required: ["page"])
        case .openPlace:
            return object(place, extra: #""minProperties":1,"maxProperties":1,"#)
        case .createNote:
            return object("\"content\":{\(text),\"maxLength\":8000}", required: ["content"])
        case .editNote:
            return object("\"note_id\":\(id),\"content\":{\(text),\"maxLength\":8000}", required: ["note_id", "content"])
        case .deleteNote:
            return object("\"note_id\":\(id)", required: ["note_id"])
        case .addHighlight:
            return object("\"text\":{\(text),\"maxLength\":2000},\(place),\(color),\"note\":{\(text),\"maxLength\":8000}",
                          required: ["text"])
        case .updateHighlight:
            return object("\"highlight_id\":\(id),\(color),\"note\":{\(text),\"maxLength\":8000}",
                          required: ["highlight_id"], extra: #""minProperties":2,"#)
        case .removeHighlight:
            return object("\"highlight_id\":\(id)", required: ["highlight_id"])
        case .addBookmark:
            return object("\"title\":{\(text),\"maxLength\":200}")
        case .renameBookmark:
            return object("\"bookmark_id\":\(id),\"title\":{\(text),\"maxLength\":200}", required: ["bookmark_id", "title"])
        case .removeBookmark:
            return object("\"bookmark_id\":\(id)", required: ["bookmark_id"])
        case .readBook:
            return object("\"title\":{\(text),\"maxLength\":500},\"start_char\":{\"type\":\"integer\",\"minimum\":0},\"max_chars\":{\"type\":\"integer\",\"minimum\":1}",
                          required: ["title"])
        case .openBook:
            return object("\"title\":{\(text),\"maxLength\":500}", required: ["title"])
        case .readAloud:
            return object(#""action":{"type":"string","enum":["start","stop","sleep_timer"]},"minutes":{"type":"integer","minimum":1,"maximum":180}"#,
                          required: ["action"])
        case .appearance:
            let sizes = TypographySettings.fontSizeRange
            return object("\"theme\":{\"type\":\"string\",\"enum\":[\"paper\",\"sepia\",\"dark\",\"oled\"]},\"font_size\":{\"type\":\"integer\",\"minimum\":\(Int(sizes.lowerBound)),\"maximum\":\(Int(sizes.upperBound))}",
                          extra: #""minProperties":1,"#)
        case .changeCollection:
            return object("\"title\":{\(text),\"maxLength\":500},\"collection\":{\(text),\"maxLength\":120},\"change\":{\"type\":\"string\",\"enum\":[\"add\",\"remove\"]}",
                          required: ["title", "collection", "change"])
        case .searchArticles:
            return object("\"query\":{\(text),\"maxLength\":256},\"unread_only\":{\"type\":\"boolean\"}")
        case .readArticle:
            return object("\"article_id\":{\(text),\"maxLength\":4096},\"start_char\":{\"type\":\"integer\",\"minimum\":0}",
                          required: ["article_id"])
        case .markArticle:
            return object("\"article_id\":{\(text),\"maxLength\":4096},\"read\":{\"type\":\"boolean\"},\"starred\":{\"type\":\"boolean\"}",
                          required: ["article_id"], extra: #""minProperties":2,"#)
        case .saveArticle, .followFeed, .importAddress:
            return object("\"url\":{\(text),\"maxLength\":2048}", required: ["url"])
        case .addHebrewBook:
            return object("\"hebrewbooks_id\":{\"type\":\"string\",\"minLength\":1,\"maxLength\":12},\"title\":{\(text),\"maxLength\":500}",
                          required: ["hebrewbooks_id", "title"])
        case .browseCatalog:
            return object("\"catalog_id\":{\(text),\"maxLength\":2048},\"item_id\":\(id),\"query\":{\(text),\"maxLength\":256}",
                          required: ["catalog_id"])
        case .addCatalogItem:
            return object("\"item_id\":\(id),\"title\":{\(text),\"maxLength\":500}", required: ["item_id", "title"])
        case .importAttachment:
            return object("\"file_name\":{\(text),\"maxLength\":500}", required: ["file_name"])
        case .shareBook:
            return object("\"title\":{\(text),\"maxLength\":500}")
        case .exportNotes:
            return object("\"title\":{\(text),\"maxLength\":500},\"format\":{\"type\":\"string\",\"enum\":[\"markdown\",\"json\"]}")
        case .saveRule:
            let flags = ["regular_expression", "enabled", "this_book_only"].map { "\"\($0)\":{\"type\":\"boolean\"}" }
            return object("\"rule_id\":\(id),\"find\":{\(text),\"maxLength\":1000},\"replace_with\":{\"type\":\"string\",\"maxLength\":1000},\"name\":{\(text),\"maxLength\":200},\(flags.joined(separator: ","))",
                          extra: #""minProperties":2,"#)
        case .deleteRule:
            return object("\"rule_id\":\(id)", required: ["rule_id"])
        case .readingStats:
            let windows = ReadingStatsWindow.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
            return object("\"period\":{\"type\":\"string\",\"enum\":[\(windows)]}")
        }
    }

    // MARK: Availability

    /// "Ask" is answered by Hanlin's own approval prompt. Only an explicit "deny" hides a tool.
    func allowed(_ preferences: AIAgentPreferences, library: Bool, reader: Bool) -> Bool {
        guard isAnywhere || reader != isLibrary, library || !needsLibraryStore else { return false }
        return categories.allSatisfy { preferences.decision(for: $0) != .deny }
    }

    private var needsLibraryStore: Bool {
        isLibrary || isAnywhere || (effect == .change && self != .appearance) || effect == .delete || self == .searchBookMeaning
    }

    /// What this reader engine can supply. Kindle books have no index for search by meaning.
    func supports(_ format: BookFormat?) -> Bool {
        switch self {
        case .pdfPage: format == .pdf
        case .searchBookMeaning: format != .azw3
        default: true
        }
    }

    /// Recheck in the same turn that releases content.
    func allowsPublication(library: Bool, reader: Bool,
                           store: any PreferenceStoring = UserDefaultsPreferenceStore()) -> Bool {
        guard let preferences = AIAgentPreferencesStore.current(store) else { return false }
        return allowed(preferences, library: library, reader: reader)
    }
}
