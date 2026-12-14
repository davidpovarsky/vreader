import Foundation

enum UnifiedSourceRoute: Hashable, Sendable {
    case allBooks, pdfs, hebrewBooks, catalog(UUID)

    var id: String {
        switch self {
        case .allBooks: return "books"
        case .pdfs: return "pdfs"
        case .hebrewBooks: return "hebrewbooks"
        case .catalog(let id): return "opds-" + id.uuidString
        }
    }
}

struct UnifiedSourceEntry: Identifiable, Equatable, Sendable {
    var id: String { route.id }
    let route: UnifiedSourceRoute
    let title: String
    let symbol: String
    let subtitle: String?
    let count: Int?
}

enum ConnectedSourcesProjection {
    static func entries(catalogs: [OPDSSavedCatalog], bookCount: Int, pdfCount: Int) -> [UnifiedSourceEntry] {
        var entries: [UnifiedSourceEntry] = [
            .init(route: .allBooks, title: String(localized: "All Books", table: "YueduSources"), symbol: "books.vertical", subtitle: nil, count: max(0, bookCount)),
            .init(route: .pdfs, title: "PDF", symbol: "doc.text", subtitle: nil, count: max(0, pdfCount)),
            .init(route: .hebrewBooks, title: "HebrewBooks", symbol: "book.closed", subtitle: nil, count: nil)
        ]
        var seen = Set<UUID>()
        for catalog in catalogs where seen.insert(catalog.id).inserted {
            let host = URLComponents(string: catalog.url)?.host
            entries.append(.init(route: .catalog(catalog.id), title: catalog.name, symbol: "globe", subtitle: host, count: nil))
        }
        return entries
    }
}
