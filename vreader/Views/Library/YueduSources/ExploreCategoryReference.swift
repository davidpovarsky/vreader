// Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. Original-source compatibility slice.
import Foundation

/// One explore category of one source, addressed the way Legado addresses it: by the
/// source's URL plus the category's title and URL. Stable across launches and across
/// a source being re-imported (which mints a new id but keeps its URL).
struct ExploreCategoryReference: Codable, Hashable, Identifiable, Sendable {
    let sourceURL: String
    let title: String
    let url: String

    var id: String { "\(sourceURL)\u{1F}\(title)\u{1F}\(url)" }

    init(sourceURL: String, title: String, url: String) {
        self.sourceURL = sourceURL
        self.title = title
        self.url = url
    }
}
