// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/ — ReaderStore owns all data and extraction in this host.
import SwiftUI
import NookKit

enum RSSSmartFeedKind: Identifiable {
    case today
    case allUnread
    case starred

    case source(Feed)
    static let smartFeeds: [Self] = [.today, .allUnread, .starred]
    var id: String { systemImage }
    var tintColor: Color {
        switch self {
        case .today: .red
        case .allUnread: .blue
        case .starred: .yellow
        case .source: .accentColor
        }
    }

    @MainActor func articles(in store: ReaderStore) -> [Article] {
        store.widgetArticles.filter { item in
            switch self {
            case .today: Calendar.current.isDateInToday(item.publishedAt)
            case .allUnread: !item.isRead
            case .starred: item.isStarred
            case .source(let feed): item.feedID == feed.id
            }
        }
    }
    @MainActor func unread(in store: ReaderStore) -> Int {
        articles(in: store).count { !$0.isRead }
    }
    @MainActor func markRead(in store: ReaderStore) {
        for item in articles(in: store) where !item.isRead {
            store.setRead(articleID: item.id, isRead: true)
        }
    }


    var title: String {
        switch self {
        case .today:
            return String(localized: "Today", bundle: .module)
        case .allUnread:
            return String(localized: "Unread", bundle: .module)
        case .starred:
            return String(localized: "Starred", bundle: .module)
        case .source(let feed): return feed.displayTitle
        }
    }

    var systemImage: String {
        switch self {
        case .today:
            return "calendar"
        case .allUnread:
            return "tray.full"
        case .starred:
            return "star.fill"
        case .source: return "dot.radiowaves.left.and.right"
        }
    }
}


struct RSSFaviconView: View {
    let source: Feed
    let size: CGFloat
    var body: some View {
        (ReaderStore.shared.faviconImage(for: source) ?? Image(systemName: "dot.radiowaves.left.and.right"))
            .resizable().scaledToFit().frame(width: size, height: size)
    }
}
struct RSSSmartFeedView: View {
    let kind: RSSSmartFeedKind

    private let store = ReaderStore.shared
    let hideTabs: @MainActor (AnyView) -> AnyView

    @State private var filter: RSSArticleTimelineFilter = .all
    @State private var searchText = ""
    @State private var selectedArticleID: String?

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()

    private var articles: [Article] {
        filter.apply(to: kind.articles(in: store), query: searchText)
    }

    private var unreadCount: Int {
        kind.unread(in: store)
    }

    var body: some View {
        Group {
            if articles.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: kind.systemImage)
                        .font(Font.largeTitle)
                        .foregroundColor(Color.secondary)

                    Text(emptyMessage)
                        .foregroundColor(Color.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(articles) { article in
                        if let source = store.feed(for: article.feedID) {
                            Button {
                                store.setRead(articleID: article.id, isRead: true)
                                selectedArticleID = article.id
                            } label: {
                                RSSArticleRow(
                                    source: source,
                                    article: article,
                                    timeFormatter: timeFormatter
                                )
                            }
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .leading) {
                                Button {
                                    store.toggleStarred(articleID: article.id)
                                } label: {
                                    Label(
                                        article.isStarred ? String(localized: "Unstar", bundle: .module) : String(localized: "Star", bundle: .module),
                                        systemImage: article.isStarred ? "star.slash" : "star"
                                    )
                                }
                                .tint(.yellow)
                            }
                            .swipeActions(edge: .trailing) {
                                Button {
                                    store.setRead(articleID: article.id, isRead: !article.isRead)
                                } label: {
                                    Label(
                                        article.isRead ? String(localized: "Mark as Unread", bundle: .module) : String(localized: "Mark as Read", bundle: .module),
                                        systemImage: article.isRead ? "envelope.badge" : "envelope.open"
                                    )
                                }
                                .tint(Color.accentColor)
                            }
                        }
                    }
                }

                .listStyle(.plain)
            }
        }
        .toolbarTitleDisplayMode(.inline)
        .refreshable { await store.refreshAllAndWait() }
        .navigationDestination(item: $selectedArticleID) { articleID in
            hideTabs(AnyView(RSSArticleReaderView(articleID: articleID)))
        }
        .searchable(text: $searchText)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(kind.title)
                        .font(Font.headline.weight(.semibold))
                        .foregroundColor(Color.primary)
                        .lineLimit(1)

                    Text(String(format: String(localized: "%d unread", bundle: .module), unreadCount))
                        .font(Font.caption)
                        .foregroundColor(Color.secondary)
                }
            }

            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker("", selection: $filter) {
                        ForEach(RSSArticleTimelineFilter.allCases) { filter in
                            Label(filter.title, systemImage: filter.systemImage)
                                .tag(filter)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()

                    Divider()

                    Button {
                        kind.markRead(in: store)
                    } label: {
                        Label(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle")
                    }
                    .disabled(unreadCount == 0)
                } label: {
                    Label(String(localized: "Filter", bundle: .module), systemImage: "line.3.horizontal.decrease")
                        .labelStyle(.iconOnly)
                        .font(Font.body)
                }
                .foregroundColor(Color.primary)
                .id("\(Locale.autoupdatingCurrent.identifier)_rss_smart_filter")
            }
        }
    }

    private var emptyMessage: String {
        switch filter {
        case .all:
            switch kind {
            case .today:
                return String(localized: "No articles today", bundle: .module)
            case .allUnread:
                return String(localized: "No unread articles", bundle: .module)
            case .starred:
                return String(localized: "No starred articles", bundle: .module)
            case .source: return String(localized: "No articles", bundle: .module)
            }
        case .unread:
            return String(localized: "No unread articles", bundle: .module)
        case .read:
            return String(localized: "No read articles", bundle: .module)
        case .favorite:
            return String(localized: "No favorites", bundle: .module)
        }
    }
}

enum RSSArticleTimelineFilter: String, CaseIterable, Identifiable {
    case all
    case unread
    case read
    case favorite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return String(localized: "All Articles", bundle: .module)
        case .unread:
            return String(localized: "Unread Articles", bundle: .module)
        case .read:
            return String(localized: "Read Articles", bundle: .module)
        case .favorite:
            return String(localized: "Starred Articles", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .all:
            return "tray.full"
        case .unread:
            return "circle.fill"
        case .read:
            return "checkmark.circle"
        case .favorite:
            return "star.fill"
        }
    }

    func apply(to records: [Article], query: String = "") -> [Article] {
        let filtered: [Article]
        switch self {
        case .all:
            filtered = records
        case .unread:
            filtered = records.filter { !$0.isRead }
        case .read:
            filtered = records.filter(\.isRead)
        case .favorite:
            filtered = records.filter(\.isStarred)
        }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return filtered }

        return filtered.filter { article in
            article.title.localizedCaseInsensitiveContains(trimmedQuery)
                || article.summary.localizedCaseInsensitiveContains(trimmedQuery)
                || (article.authors.first?.localizedCaseInsensitiveContains(trimmedQuery) ?? false)
        }
    }
}

private struct RSSArticleRow: View {
    let source: Feed
    let article: Article
    let timeFormatter: DateFormatter

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                statusIndicator
                    .frame(width: 12, height: 12)
                    .padding(.top, 4)

                VStack(alignment: .leading, spacing: 6) {
                    Text(article.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? String(localized: "Untitled", bundle: .module) : article.title.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(Font.headline)
                        .fontWeight(.bold)
                        .foregroundColor(Color.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if !article.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(article.summary.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(Font.subheadline)
                            .foregroundColor(Color.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }

                    HStack(alignment: .center, spacing: 6) {
                        RSSFaviconView(source: source, size: 16)

                        Text(metadataText)
                            .font(Font.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(Color.secondary)
                            .lineLimit(1)

                        if let pubDate = Optional(article.publishedAt) {
                            Text("•")
                                .font(Font.caption)
                                .foregroundColor(Color.secondary)
                            Text(timeFormatter.string(from: pubDate))
                                .font(Font.caption)
                                .foregroundColor(Color.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)

            Divider()
                .padding(.leading, 38)
                .opacity(0.5)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if article.isStarred {
            Image(systemName: "star.fill")
                .font(Font.system(size: 11, weight: .semibold))
                .foregroundColor(.yellow)
        } else if !article.isRead {
            Circle()
                .fill(Color.accentColor)
        } else {
            Color.clear
        }
    }

    private var metadataText: String {
        if let author = article.authors.first?.trimmingCharacters(in: .whitespacesAndNewlines), !author.isEmpty {
            return "\(source.displayTitle) - \(author)"
        }
        return source.displayTitle
    }
}
