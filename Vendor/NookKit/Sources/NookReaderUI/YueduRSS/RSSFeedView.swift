// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/RSSFeedView.swift, RSSFaviconView.swift — ReaderStore owns all data and extraction in this host.
import NookKit
import SwiftUI

enum RSSSmartFeedKind: Identifiable {
    case today
    case allUnread
    case starred

    static let smartFeeds: [Self] = [.today, .allUnread, .starred]
    var id: String { systemImage }
    @MainActor func articles(in store: ReaderStore) -> [Article] {
        store.widgetArticles.filter { item in
            switch self {
            case .today: Calendar.current.isDateInToday(item.publishedAt)
            case .allUnread: !item.isRead
            case .starred: item.isStarred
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
        }
    }
}

struct RSSFaviconView: View {
    let source: Feed
    var size: CGFloat = 28

    /// Host: ReaderStore finds, keeps and refreshes the icons.
    private var image: Image? { ReaderStore.shared.faviconImage(for: source) }

    var body: some View {
        Group {
            if let image {
                image
                    .resizable()
                    .scaledToFit()
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(4, size * 0.18), style: .continuous))
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: max(4, size * 0.18), style: .continuous)
            .fill(DSColor.accent.opacity(0.14))
            .overlay {
                Image(systemName: "newspaper")
                    .font(DSFont.fixed(size: size * 0.48, weight: .semibold))
                    .foregroundColor(DSColor.accent)
            }
    }
}

// MARK: - RSSSmartFeedView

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
                        .font(DSFont.largeTitle)
                        .foregroundColor(DSColor.textSecondary)

                    Text(emptyMessage)
                        .foregroundColor(DSColor.textSecondary)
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
                                .tint(DSColor.swipeAction)
                            }
                        }
                    }
                }
                .softScrollEdges()
                .listStyle(.plain)
            }
        }
        .toolbarTitleDisplayMode(.inline)
        .themedAppSurface()
        .refreshable { await store.refreshAllAndWait() }
        .navigationDestination(item: $selectedArticleID) { articleID in
            hideTabs(AnyView(RSSArticleReaderView(articleID: articleID)))
        }
        .rssFeedSearchBarIfAvailable(searchText: $searchText)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(kind.title)
                        .font(DSFont.headline.weight(.semibold))
                        .foregroundColor(DSColor.textPrimary)
                        .lineLimit(1)

                    Text(String(format: String(localized: "%d unread", bundle: .module), unreadCount))
                        .font(DSFont.caption)
                        .foregroundColor(DSColor.textSecondary)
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
                        .font(DSFont.toolbarIcon)
                }
                .foregroundColor(DSColor.textPrimary)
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

// MARK: - RSSFeedView

struct RSSFeedView: View {
    let source: Feed

    private let store = ReaderStore.shared
    let hideTabs: @MainActor (AnyView) -> AnyView

    @State private var filter: RSSArticleTimelineFilter = .all
    @State private var searchText = ""
    @State private var selectedArticleID: String?

    /// Host: upstream's tabs are a source's own sections, which ReaderStore's feeds do not
    /// have. Here they are the categories this feed's articles carry. Nil shows everything.
    @State private var selectedCategoryID: String?

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()

    private var currentSource: Feed {
        store.feed(for: source.id) ?? source
    }

    private var articles: [Article] {
        var records = feedArticles
        if let id = selectedCategoryID, categories.contains(where: { $0.id == id }) {
            records = records.filter { $0.categories.contains(id) }
        }
        return filter.apply(to: records, query: searchText)
    }

    private var unreadCount: Int {
        store.unreadCount(feedID: currentSource.id)
    }

    private var showsCategoryPicker: Bool {
        !categories.isEmpty
    }

    private var feedArticles: [Article] {
        store.widgetArticles.filter { $0.feedID == source.id }
    }

    private var categories: [ArticleCategory] {
        let used = Set(feedArticles.flatMap(\.categories))
        return store.categories.filter { used.contains($0.id) }
    }

    private var isLoading: Bool { store.isRefreshing(feedID: source.id) }

    var body: some View {
        List {
            if isLoading && articles.isEmpty {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 300)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            } else if currentSource.healthScore <= 0, feedArticles.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(DSFont.largeTitle)
                        .foregroundColor(DSColor.textSecondary)

                    Text("Couldn't refresh this feed", bundle: .module)
                        .foregroundColor(DSColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .frame(maxWidth: .infinity, minHeight: 300)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            } else if articles.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "newspaper")
                        .font(DSFont.largeTitle)
                        .foregroundColor(DSColor.textSecondary)

                    Text(emptyMessage)
                        .foregroundColor(DSColor.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 300)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            } else {
                ForEach(articles) { article in
                    Button {
                        store.setRead(articleID: article.id, isRead: true)
                        selectedArticleID = article.id
                    } label: {
                        RSSArticleRow(
                            source: currentSource,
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
                        .tint(DSColor.swipeAction)
                    }
                }
            }
        }
        .softScrollEdges()
        .listStyle(.plain)
        .refreshable {
            await refresh()
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if showsCategoryPicker {
                categoryPicker
            }
        }
        .toolbarTitleDisplayMode(.inline)
        .themedAppSurface()
        .navigationDestination(item: $selectedArticleID) { articleID in
            hideTabs(AnyView(RSSArticleReaderView(articleID: articleID)))
        }
        .rssFeedSearchBarIfAvailable(searchText: $searchText)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(currentSource.displayTitle)
                        .font(DSFont.headline.weight(.semibold))
                        .foregroundColor(DSColor.textPrimary)
                        .lineLimit(1)

                    Text(String(format: String(localized: "%d unread", bundle: .module), unreadCount))
                        .font(DSFont.caption)
                        .foregroundColor(DSColor.textSecondary)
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
                        Task { await refresh() }
                    } label: {
                        Label(String(localized: "Refresh Feed", bundle: .module), systemImage: "arrow.clockwise")
                    }
                    .disabled(isLoading || ReaderStore.isManagedFeed(source.id))
                } label: {
                    Label(String(localized: "Filter", bundle: .module), systemImage: "line.3.horizontal.decrease")
                        .labelStyle(.iconOnly)
                        .font(DSFont.toolbarIcon)
                }
                .foregroundColor(DSColor.textPrimary)
                .id("\(Locale.autoupdatingCurrent.identifier)_rss_filter")
            }
        }
        .task(id: source.id) {
            if feedArticles.isEmpty {
                await refresh()
            }
        }
    }

    private var emptyMessage: String {
        switch filter {
        case .all:
            return String(localized: "No articles", bundle: .module)
        case .unread:
            return String(localized: "No unread articles", bundle: .module)
        case .read:
            return String(localized: "No read articles", bundle: .module)
        case .favorite:
            return String(localized: "No favorites", bundle: .module)
        }
    }

    // MARK: - Category tabs

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.sm) {
                categoryTab(nil, title: String(localized: "All", bundle: .module))
                ForEach(categories) { category in
                    categoryTab(category.id, title: category.name.isEmpty ? String(localized: "Untitled", bundle: .module) : category.name)
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(.bar)
    }

    private func categoryTab(_ id: String?, title: String) -> some View {
        let isSelected = selectedCategoryID == id
        return Button {
            selectedCategoryID = id
        } label: {
            Text(title)
                .font(DSFont.subheadline.weight(.medium))
                .padding(.horizontal, DSSpacing.md)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(isSelected ? DSColor.accent : DSColor.neutralControlFill)
                )
                .foregroundStyle(isSelected ? AnyShapeStyle(DSColor.textOnAccent) : AnyShapeStyle(DSColor.textPrimary))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func refresh() async {
        guard !ReaderStore.isManagedFeed(source.id) else { return }
        await store.refreshFeedsAndWait(ids: [source.id])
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
                        .font(DSFont.headline)
                        .fontWeight(.bold)
                        .foregroundColor(DSColor.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if !article.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(article.summary.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(DSFont.subheadline)
                            .foregroundColor(DSColor.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }

                    HStack(alignment: .center, spacing: 6) {
                        RSSFaviconView(source: source, size: 16)

                        Text(metadataText)
                            .font(DSFont.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(DSColor.textSecondary)
                            .lineLimit(1)

                        if let pubDate = Optional(article.publishedAt) {
                            Text("•")
                                .font(DSFont.caption)
                                .foregroundColor(DSColor.textSecondary)
                            Text(timeFormatter.string(from: pubDate))
                                .font(DSFont.caption)
                                .foregroundColor(DSColor.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let url = article.feedImageURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else if phase.error != nil {
                            Color.clear
                        } else {
                            Color.gray.opacity(0.1)
                        }
                    }
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .padding(.leading, 4)
                }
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
                .font(DSFont.fixed(size: 11, weight: .semibold))
                .foregroundColor(.yellow)
        } else if !article.isRead {
            Circle()
                .fill(DSColor.accent)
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

private struct RSSFeedSearchBarIOS18: ViewModifier {
    @Binding var searchText: String

    func body(content: Content) -> some View {
        content
            .searchable(
                text: $searchText,
                placement: .toolbar,
                prompt: String(localized: "Search Articles", bundle: .module)
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}

@available(iOS 26.0, *)
private struct RSSFeedSearchBar: ViewModifier {
    @Binding var searchText: String

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        content
            .searchable(
                text: $searchText,
                placement: .toolbar,
                prompt: String(localized: "Search Articles", bundle: .module)
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .toolbar {
                DefaultToolbarItem(
                    kind: .search,
                    placement: .bottomBar
                )
            }
        #else
        content
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: String(localized: "Search Articles", bundle: .module)
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #endif
    }
}

private extension View {
    @ViewBuilder
    func rssFeedSearchBarIfAvailable(searchText: Binding<String>) -> some View {
        if #available(iOS 26.0, *) {
            self.modifier(RSSFeedSearchBar(searchText: searchText))
        } else {
            self.modifier(RSSFeedSearchBarIOS18(searchText: searchText))
        }
    }
}
