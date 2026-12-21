import Foundation
import NookKit

/// The articles the user follows or saved, through the article reader's own store.
@MainActor
struct NavonArticleTools {
    /// Leaves room for the title and the notice inside `NavonToolRunner.maxBytes`.
    static let pageBytes = 9_500

    let store: ReaderStore

    init(store: ReaderStore = .shared) { self.store = store }

    func run(_ action: NavonAppAction, input: JSONValue) async throws -> ToolResult {
        await store.bootstrap()
        await store.configureLocalStorageIfNeeded()
        let content: String
        switch action {
        case .searchArticles:
            return AIReaderToolOutput.boundedResult(
                try search(input["query"]?.stringValue ?? "", unreadOnly: input["unread_only"]?.boolValue ?? false),
                maxBytes: NavonToolRunner.maxBytes)
        case .readArticle:
            let article = try article(input)
            return AIReaderToolOutput.boundedResult(
                Self.page(await body(of: article), title: article.title, from: input["start_char"]?.intValue ?? 0),
                maxBytes: NavonToolRunner.maxBytes)
        case .markArticle:
            let id = try article(input).id
            if let isRead = input["read"]?.boolValue { store.setRead(articleID: id, isRead: isRead) }
            if let isStarred = input["starred"]?.boolValue { store.setStarred(articleID: id, isStarred: isStarred) }
            content = "The article was marked."
        case .saveArticle:
            let url = try Self.webAddress(input)
            do { _ = try await store.saveLink(urlString: url) } catch {
                throw NavonToolRunner.Failure.message("The page could not be saved.")
            }
            content = "The page is in Saved Links."
        case .followFeed:
            let url = try Self.webAddress(input)
            do { try await store.addFeed(urlString: url) } catch {
                throw NavonToolRunner.Failure.message("No articles could be found at that address.")
            }
            content = "The site's articles are now followed."
        default: throw NavonToolRunner.Failure.message("Unavailable.")
        }
        return ToolResult(toolUseID: "", content: content, isError: false)
    }

    private func article(_ input: JSONValue) throws -> Article {
        guard let id = input["article_id"]?.stringValue, let article = store.article(withID: id) else {
            throw NavonToolRunner.Failure.message("That article is no longer in the list. Search for it again.")
        }
        return article
    }

    private func search(_ query: String, unreadOnly: Bool) throws -> String {
        let feeds = Dictionary(store.feeds.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        let rows = Self.matching(store.widgetArticles, query: query, unreadOnly: unreadOnly).map {
            ["article_id": $0.id, "title": ToolResultText.oneLine($0.title, maxChars: 160),
             "source": ToolResultText.oneLine(feeds[$0.feedID] ?? "", maxChars: 80),
             "date": $0.publishedAt.formatted(.iso8601.year().month().day()),
             "state": ($0.isRead ? "read" : "unread") + ($0.isStarred ? ", starred" : "")]
        }
        return try AIReaderToolOutput.encode(rows)
    }

    /// Newest first. Every word must appear in the title, summary or text.
    static func matching(_ articles: [Article], query: String, unreadOnly: Bool, limit: Int = 25) -> [Article] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return Array(articles.lazy.filter { article in
            if unreadOnly, article.isRead { return false }
            let text = ([article.title, article.summary] + article.bodyParagraphs).joined(separator: "\n")
            return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }.sorted { $0.publishedAt > $1.publishedAt }.prefix(limit))
    }

    /// The text the article reader would show. Loading it is what opening the article does.
    private func body(of article: Article) async -> String {
        store.ensureReaderContent(for: article)
        for _ in 0..<60 {
            guard !Task.isCancelled, store.readerContentState(for: article) == .loading else { break }
            try? await Task.sleep(for: .milliseconds(200))
        }
        if case .ready(let html) = store.readerContentState(for: article) {
            let text = Self.plainText(html)
            if !text.isEmpty { return text }
        }
        let text = article.contentHTML.map(Self.plainText) ?? article.bodyParagraphs.joined(separator: "\n")
        return text.isEmpty ? Self.plainText(article.summary) : text
    }

    static func page(_ text: String, title: String, from start: Int) -> String {
        let rest = text.dropFirst(max(0, start))
        guard !rest.isEmpty else { return start > 0 ? "There is no more text." : "This article has no text on this device." }
        // Pointed Hebrew takes many bytes a letter, so the page is measured, not counted.
        var bytes = 0
        let page = rest.prefix { bytes += $0.utf8.count; return bytes <= pageBytes }
        let next = max(0, start) + page.count
        let more = page.count < rest.count ? "\n\nContinues at start_char \(next)." : ""
        return "\(ToolResultText.oneLine(title, maxChars: 200))\n\n\(page)\(more)"
    }

    static func plainText(_ html: String) -> String {
        let dropped = html.replacingOccurrences(
            of: #"<(script|style)\b[^>]*>.*?</\1>|<!--.*?-->"#, with: "", options: [.regularExpression, .caseInsensitive])
        let lines = dropped.replacingOccurrences(
            of: #"</(p|div|li|h[1-6]|blockquote|tr)>|<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        return HTMLHelper.stripHTMLTags(lines).components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Only a public web address. The approval shows this same address.
    static func webAddress(_ input: JSONValue) throws -> String {
        guard let raw = input["url"]?.stringValue, let url = URL(string: raw),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.user == nil, url.password == nil,
              let host = url.host(), host.contains("."), !host.hasSuffix(".local"),
              host.rangeOfCharacter(from: .letters) != nil, !host.contains(":")
        else { throw NavonToolRunner.Failure.message("That is not a web address that can be saved.") }
        return raw
    }
}
