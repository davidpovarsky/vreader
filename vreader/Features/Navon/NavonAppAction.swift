import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// The app's existing tools offered to a Hanlin conversation, beside `NavonReadAction`.
/// Hanlin owns the model loop, the approval prompt and the remembered permissions.
enum NavonAppAction: String, CaseIterable {
    // The open book
    case location = "asufa_current_location"
    case section = "asufa_read_current_section"
    case chapter = "asufa_read_current_chapter"
    case searchBook = "asufa_search_this_book"
    case searchBookMeaning = "asufa_search_this_book_by_meaning"
    case pdfPage = "asufa_read_pdf_page"
    case openPlace = "asufa_open_place"
    case createNote = "asufa_create_note"
    case editNote = "asufa_edit_note"
    case deleteNote = "asufa_delete_note"
    case addHighlight = "asufa_add_highlight"
    case updateHighlight = "asufa_update_highlight"
    case removeHighlight = "asufa_remove_highlight"
    case addBookmark = "asufa_add_bookmark"
    case renameBookmark = "asufa_rename_bookmark"
    case removeBookmark = "asufa_remove_bookmark"
    // The library
    case readBook = "asufa_read_library_book"
    case openBook = "asufa_open_library_book"
    case searchLibraryMeaning = "asufa_search_library_by_meaning"
    case collections = "asufa_list_collections"
    case readingStats = "asufa_reading_stats"

    enum Effect { case read, navigate, change, delete }

    var effect: Effect {
        switch self {
        case .openPlace, .openBook: .navigate
        case .createNote, .editNote, .addHighlight, .updateHighlight, .addBookmark, .renameBookmark: .change
        case .deleteNote, .removeHighlight, .removeBookmark: .delete
        default: .read
        }
    }

    /// Tools for the library chat. The rest belong to the reader that opened the chat.
    var isLibrary: Bool {
        switch self {
        case .readBook, .openBook, .searchLibraryMeaning, .collections, .readingStats: true
        default: false
        }
    }

    /// Every category the app's own policy checks for this action.
    var categories: Set<AIToolPermissionCategory> {
        switch self {
        case .openPlace: [.navigateReader]
        case .createNote, .addHighlight, .addBookmark: [.writeAnnotations]
        case .editNote, .updateHighlight, .renameBookmark: [.modifyAnnotations]
        case .deleteNote, .removeHighlight, .removeBookmark: [.removeData]
        case .openBook: [.readOtherBooks, .navigateReader]
        case .readBook, .searchLibraryMeaning, .collections, .readingStats: [.readOtherBooks]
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

    /// Hanlin remembers an approval per scope. A deletion's scope names the record,
    /// so an approval never covers a second deletion.
    var approval: HanlinToolApprovalDescriptor {
        HanlinToolApprovalDescriptor(scopeParameters: deletedRecordParameter.map { [$0] } ?? [])
    }

    var deletedRecordParameter: String? {
        switch self {
        case .deleteNote: "note_id"
        case .removeHighlight: "highlight_id"
        case .removeBookmark: "bookmark_id"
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
        case .location, .section, .chapter, .collections:
            return object()
        case .searchBook, .searchBookMeaning, .searchLibraryMeaning:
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
        case .readingStats:
            let windows = ReadingStatsWindow.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
            return object("\"period\":{\"type\":\"string\",\"enum\":[\(windows)]}")
        }
    }

    // MARK: Availability

    /// "Ask" is answered by Hanlin's own approval prompt. Only an explicit "deny" hides a tool.
    func allowed(_ preferences: AIAgentPreferences, library: Bool, reader: Bool) -> Bool {
        guard reader != isLibrary, library || !needsLibraryStore else { return false }
        return categories.allSatisfy { preferences.decision(for: $0) != .deny }
    }

    private var needsLibraryStore: Bool {
        isLibrary || effect == .change || effect == .delete || self == .searchBookMeaning
    }

    /// What this reader engine can supply. Kindle books have no exact text anchor
    /// outside their own page script, and no persistent search index.
    func supports(_ format: BookFormat?) -> Bool {
        switch self {
        case .pdfPage: format == .pdf
        case .addHighlight, .searchBook, .searchBookMeaning: format != .azw3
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
