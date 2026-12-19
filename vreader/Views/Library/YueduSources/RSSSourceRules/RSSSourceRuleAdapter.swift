import CryptoKit
import Foundation
import NookKit
import NookReaderUI
import SwiftData
import SwiftUI

@MainActor
enum RSSSourceRuleAdapter {
    enum Failure: Error, Equatable {
        case noAssignment, unavailableSource, invalidArticle, emptyBody
    }

    static func install(into store: ReaderStore, context: ModelContext) {
        // Never send a book site's cookies, API keys or custom headers to feed-supplied links.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        let client = BookSourceHTTPClient(session: URLSession(configuration: configuration))
        store.sourceRuleExtractor = { [weak store] article in
            guard let store, store.feeds.contains(where: { $0.id == article.feedID }) else {
                throw Failure.noAssignment
            }
            return try await extract(feedID: article.feedID, url: article.url, context: context) { url, _ in
                try await client.fetchPage(url: url)
            }
        }
        ArticleSourceRuleRegistration.settings = { reader in
            AnyView(RSSSourceAssignments(store: reader).environment(\.modelContext, context))
        }
    }

    static func key(_ feedID: String) -> String {
        let hash = SHA256.hash(data: Data(feedID.utf8)).map { String(format: "%02x", $0) }.joined()
        return "asufa.article.sourceRule." + hash
    }

    static func eligible(_ source: BookSource) -> Bool {
        source.enabled && source.sourceType == 0 && source.compatibilityLevel != "Unsupported"
            && !(source.ruleContent?.content?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    static func extract(
        feedID: String, url: URL, context: ModelContext, defaults: UserDefaults = .standard,
        fetch: @escaping HTMLFetchProvider
    ) async throws -> String {
        let assignment = key(feedID)
        guard !feedID.isEmpty, let data = defaults.data(forKey: assignment),
              let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data)
        else { throw Failure.noAssignment }
        guard let source = try context.fetch(FetchDescriptor<BookSource>()).first(where: {
            $0.persistentModelID == id && eligible($0)
        }) else { throw Failure.unavailableSource }
        guard let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil
        else { throw Failure.invalidArticle }

        // Only this article, never a book's "next chapter" or its authenticated headers.
        let rules = source.ruleContentData
        let snapshot = BookSourceSnapshot(sourceURL: source.sourceURL, sourceName: source.sourceName,
                                          ruleContent: source.ruleContent)
        let pipeline = BookSourcePipeline(fetchHTML: fetch, maxPaginationDepth: 1)
        let body = try await pipeline.chapterContent(source: snapshot, chapterUrl: url.absoluteString)
        try Task.checkCancellation()
        guard defaults.data(forKey: assignment) == data, source.modelContext != nil,
              !source.isDeleted, eligible(source), source.ruleContentData == rules
        else { throw Failure.unavailableSource }
        let paragraphs = body.split(whereSeparator: { $0.isNewline }).compactMap { line -> String? in
            let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let escaped = text.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            return "<p dir=\"auto\">" + escaped + "</p>"
        }
        guard !paragraphs.isEmpty else { throw Failure.emptyBody }
        return paragraphs.joined(separator: "\n")
    }
}

private struct RSSSourceAssignments: View {
    let store: ReaderStore
    @Query(sort: \BookSource.sourceName) private var sources: [BookSource]

    var body: some View {
        let choices = sources.filter { RSSSourceRuleAdapter.eligible($0) }
        List {
            if choices.isEmpty { Text("No Book Sources") }
            NavigationLink { BookSourceListView() } label: { Label("Book Sources", systemImage: "books.vertical") }
            ForEach(store.feeds) { feed in
                RSSSourceSelection(feed: feed, sources: choices) {
                    store.invalidateSourceRule(for: feed.id)
                }
            }
        }
        .navigationTitle("Book Sources")
    }
}

private struct RSSSourceSelection: View {
    let feed: NookKit.Feed
    let sources: [BookSource]
    let invalidate: () -> Void
    @AppStorage private var saved: Data

    init(feed: NookKit.Feed, sources: [BookSource], invalidate: @escaping () -> Void) {
        self.feed = feed
        self.sources = sources
        self.invalidate = invalidate
        _saved = AppStorage(wrappedValue: Data(), RSSSourceRuleAdapter.key(feed.id))
    }

    var body: some View {
        Picker(selection: Binding<PersistentIdentifier?>(
            get: {
                guard let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: saved),
                      sources.contains(where: { $0.persistentModelID == id }) else { return nil }
                return id
            },
            set: { id in
                saved = id.flatMap { try? JSONEncoder().encode($0) } ?? Data()
                invalidate()
            }
        )) {
            Text("None").tag(PersistentIdentifier?.none)
            ForEach(sources) { source in
                Text(verbatim: source.sourceName).tag(Optional(source.persistentModelID))
            }
        } label: {
            Text(verbatim: feed.displayTitle)
        }
    }
}
