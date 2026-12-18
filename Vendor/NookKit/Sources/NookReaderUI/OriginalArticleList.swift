import SwiftUI
import NookKit
private struct DrawerSearch: ViewModifier {
    @Binding var text: String
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $text, prompt: Text("Search Articles", bundle: .module))
        } else {
            content
        }
    }
}

struct ArticleList: View {
    @Bindable var store: ReaderStore
    @Binding var selection: Article.ID?
    /// Whether this list owns the search field. True on iPad (the split-view list
    /// shows the standard always-available search drawer); false in the compact
    /// tab shell, where `ReaderPushingList` presents search from a toolbar button.
    var managesSearch: Bool = true
    /// Provided only where switching to "All Articles" makes sense (the Unread
    /// view). When set and the empty Unread list is shown, a button offers it.
    var onShowAllArticles: (() -> Void)? = nil
    @AppStorage("readerViewMode") private var readerViewMode = ReaderViewMode.reader
    @AppStorage(ReaderStore.translateListTitlesKey) private var translateListTitles = false
    @AppStorage(AppLanguage.storageKey) private var appLanguage = AppLanguage.system
    @AppStorage(TranslationSettings.titleProviderKey) private var titleProvider = TranslationProvider.appleIntelligence.rawValue
    @AppStorage(TranslationSettings.geminiKeyConfiguredKey) private var geminiKeyConfigured = false
    /// Gates the tutorial-spotlight frame publisher below: mounted only while
    /// the list spotlight is requested or showing, never in steady state.
    @Environment(TourCoordinator.self) private var tour
    /// Collapse driver for the custom liquid-glass tab bar (iPhone shell).
    @Environment(TabBarChrome.self) private var tabChrome
    /// Shared, on-device title translator for the opt-in "translate list titles"
    /// experiment. Reading its `state(for:)` in `row` observes streaming updates.
    private let titleTranslator = ListTitleTranslator.shared

    var body: some View {
        ScrollViewReader { proxy in
            list
                // Read here rather than at the shell, because a preference does not
                // reliably leave a TabView page: the shell's reader saw nothing and
                // the spotlight fell back to a guessed rectangle instead of the row.
                // Handing it to the coordinator crosses the boundary the preference
                // could not, and does it from a callback rather than during layout.
                .onPreferenceChange(FirstRowFrameKey.self) { frame in
                    if tour.firstRowFrame != frame { tour.firstRowFrame = frame }
                }
                // Native re-tap semantics: re-tapping the selected tab scrolls
                // the visible list back to the top.
                .onChange(of: tabChrome.scrollToTopSignal) { _, _ in
                    guard let first = store.visibleArticles.first?.id else { return }
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                        proxy.scrollTo(first, anchor: .top)
                    }
                }
        }
    }

    private var list: some View {
        List(store.visibleArticles, selection: $selection) { article in
            row(article)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("nookArticleRow_\(article.id)")
                // Drive the dwell-based, off-screen-cancelling title translation
                // queue (no-op unless the experiment is enabled).
                .onAppear { titleTranslator.rowAppeared(id: article.id, title: article.title) }
                .onDisappear { titleTranslator.rowDisappeared(id: article.id) }
                // Publish the first row's global frame so the tutorial can
                // spotlight it exactly. Mounted only while the spotlight is
                // live: an always-on GeometryReader would emit this preference
                // on every scroll frame and re-evaluate the consumer forever.
                .background {
                    if tour.listHintActive, article.id == store.visibleArticles.first?.id {
                        GeometryReader { g in
                            Color.clear.preference(key: FirstRowFrameKey.self, value: g.frame(in: .global))
                        }
                    }
                }
                .tag(article.id)
                // Paint the selection ourselves. A selected row's text is drawn
                // in the white SwiftUI expects to sit on a filled highlight, but
                // this plain list hides its own background for the warm one
                // behind it — so the fill never appeared and the row read as an
                // empty outlined box with white text on cream. Only the iPad
                // split view keeps a selection; the compact shell's binding is
                // nil whenever its list is on screen, so nothing changes there.
                .listRowBackground(article.id == selection ? Color.accentColor : Color.clear)
                .swipeActions(edge: .leading) {
                    Button {
                        store.setRead(articleID: article.id, isRead: !article.isRead)
                    } label: {
                        Label(
                            article.isRead
                                ? String(localized: "Unread", bundle: .module)
                                : String(localized: "Read", bundle: .module),
                            systemImage: article.isRead ? "circle" : "checkmark.circle"
                        )
                    }
                    .tint(.blue)
                }
                .swipeActions(edge: .trailing) {
                    Button {
                        store.toggleStarred(articleID: article.id)
                    } label: {
                        Label(String(localized: "Star", bundle: .module), systemImage: article.isStarred ? "star.slash" : "star")
                    }
                    .tint(.yellow)

                    // Saving is done from Settings › Offline; the row only offers
                    // removal of an already-saved article.
                    if store.isOfflineSaved(article.id) {
                        Button(role: .destructive) {
                            store.removeOffline(article.id)
                        } label: {
                            Label(String(localized: "Remove Download", bundle: .module), systemImage: "arrow.down.circle.fill")
                        }
                        .tint(.indigo)
                    }
                }
                .contextMenu {
                    Button {
                        store.setRead(articleID: article.id, isRead: !article.isRead)
                    } label: {
                        Label(
                            article.isRead
                                ? String(localized: "Mark as Unread", bundle: .module)
                                : String(localized: "Mark as Read", bundle: .module),
                            systemImage: article.isRead ? "circle" : "checkmark.circle"
                        )
                    }
                    Button {
                        store.toggleStarred(articleID: article.id)
                    } label: {
                        Label(
                            article.isStarred
                                ? String(localized: "Unstar", bundle: .module)
                                : String(localized: "Star", bundle: .module),
                            systemImage: article.isStarred ? "star.slash" : "star"
                        )
                    }
                    if store.isOfflineSaved(article.id) {
                        Button {
                            store.removeOffline(article.id)
                        } label: {
                            Label(String(localized: "Remove Download", bundle: .module), systemImage: "arrow.down.circle.fill")
                        }
                    }
                    Menu {
                        CategoryMenuItems(store: store, article: article)
                    } label: {
                        Label(String(localized: "Categories", bundle: .module), systemImage: "tag")
                    }
                    Button {
                        store.selectedArticleID = article.id
                        store.browserMode = store.feed(for: article.feedID)?.preferredViewMode ?? readerViewMode
                        store.isBrowserPresented = true
                    } label: {
                        Label(String(localized: "Open in Browser", bundle: .module), systemImage: "safari")
                    }
                    ShareLink(item: article.url) {
                        Label(String(localized: "Share", bundle: .module), systemImage: "square.and.arrow.up")
                    }
                }
                // Transparent rows so the warm list background shows through.
                .listRowBackground(Color.clear)
                // No divider above the first row or below the last — only between rows.
                .listRowSeparator(article.id == store.visibleArticles.first?.id ? .hidden : .automatic, edges: .top)
                .listRowSeparator(article.id == store.visibleArticles.last?.id ? .hidden : .automatic, edges: .bottom)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color("ListBackground", bundle: .module).ignoresSafeArea())
        .navigationTitle(store.selectedSourceTitle)
        .modifier(DrawerSearch(text: $store.searchText, enabled: managesSearch))
        .toolbar {
            // Offline saving is done from Settings › Offline; the list only shows
            // an in-progress download's status, never a save button.
            ToolbarItem(placement: .topBarTrailing) {
                if let progress = store.offlineDownloadProgress {
                    HStack(spacing: 6) {
                        ProgressView()
                        Text("\(progress.completed)/\(progress.total)").font(.caption).monospacedDigit()
                    }
                }
            }
        }
        .onChange(of: store.searchText) { _, _ in store.debounceSearch() }
        // Hold new title translations while the list is in motion: their row-
        // height reveal animations and streaming text updates are the main
        // source of mid-scroll jank. Queued rows start once the scroll settles.
        .onScrollPhaseChange { oldPhase, newPhase in
            titleTranslator.setScrolling(newPhase != .idle)
            // The tab bar's expand hold protects only the scroll in flight when
            // the user tapped: settling OR starting a fresh gesture releases it,
            // so the first scroll after arriving on this screen minimizes.
            if newPhase == .idle || oldPhase == .idle { tabChrome.releaseExpandHold() }
        }
        // Feed the custom tab bar's collapse hysteresis (iPhone shell; the
        // chrome is inert on iPad where no custom bar reads it). Bounded to the
        // scrollable range so elastic overscroll can't masquerade as scrolling.
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            let maxY = max(0, geo.contentSize.height - geo.containerSize.height)
            return min(max(0, geo.contentOffset.y + geo.contentInsets.top), maxY)
        } action: { _, y in
            tabChrome.noteScroll(offsetY: y)
        }
        .refreshable { await refreshCurrent() }
        .overlay {
            if store.visibleArticles.isEmpty { emptyState }
        }
        .onAppear { configureTitleTranslator() }
        .onChange(of: translateListTitles) { _, _ in configureTitleTranslator() }
        .onChange(of: appLanguage) { _, _ in configureTitleTranslator() }
        .onChange(of: titleProvider) { _, _ in configureTitleTranslator() }
        .onChange(of: geminiKeyConfigured) { _, _ in configureTitleTranslator() }
    }

    /// Feeds the shared title translator the current on/off flag and target
    /// language. Turning the flag off or switching languages cancels in-flight
    /// work inside the translator.
    private func configureTitleTranslator() {
        titleTranslator.configure(
            enabled: translateListTitles,
            targetLanguageName: titleTargetLanguageName,
            targetLanguageCode: titleTargetLanguageCode
        )
    }

    private var titleTargetLocale: Locale {
        appLanguage == .system ? Locale.current : appLanguage.locale
    }

    /// The target language's English name for the model (e.g. "Korean"),
    /// disambiguating Chinese by script — matches the reader's mapping.
    private var titleTargetLanguageName: String {
        let language = titleTargetLocale.language
        if let script = language.script?.identifier {
            if script == "Hans" { return "Simplified Chinese" }
            if script == "Hant" { return "Traditional Chinese" }
        }
        let code = language.languageCode?.identifier ?? "en"
        return Locale(identifier: "en_US").localizedString(forLanguageCode: code) ?? code
    }

    private var titleTargetLanguageCode: String {
        titleTargetLocale.language.languageCode?.identifier ?? "en"
    }

    /// Empty-list states that teach instead of dead-ending: a first refresh in
    /// flight shows that posts are on their way (the moment right after the
    /// tour's "Start Reading"), an empty library points at following a site,
    /// Starred teaches the double-tap, and the empty Unread view offers All.
    @ViewBuilder
    private var emptyState: some View {
        if store.isRefreshing {
            ContentUnavailableView {
                Label {
                    Text("Fetching new posts…", bundle: .module)
                } icon: {
                    ProgressView()
                }
            } description: {
                Text("Your sites are being checked for their latest posts.", bundle: .module)
            }
        } else if store.feeds.isEmpty, store.activeSearchQuery.isEmpty {
            ContentUnavailableView {
                Label(String(localized: "Follow your first site", bundle: .module), systemImage: "plus.circle")
            } description: {
                Text("Posts from the sites you follow will gather here.", bundle: .module)
            }
        } else if store.smartSelection == .starred, store.feedSelection.isEmpty,
                  store.activeSearchQuery.isEmpty {
            ContentUnavailableView {
                Label(String(localized: "Nothing starred yet", bundle: .module), systemImage: "star")
            } description: {
                Text("Double-tap any article while reading to star it — starred stories live here.", bundle: .module)
            }
        } else if let onShowAllArticles,
           store.smartSelection == .unread,
           store.feedSelection.isEmpty,
           store.activeSearchQuery.isEmpty {
            ContentUnavailableView {
                Label(String(localized: "You're All Caught Up", bundle: .module), systemImage: "checkmark.circle")
            } description: {
                Text("No unread articles right now.", bundle: .module)
            } actions: {
                Button(String(localized: "View All Articles", bundle: .module)) { onShowAllArticles() }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            // Keep the selected collection visible after removing its last
            // download, and distinguish an empty search from an empty feed.
            let state = store.articleEmptyState
            ContentUnavailableView {
                Label { Text(verbatim: state.title) } icon: { Image(systemName: state.symbol) }
            } description: {
                Text(verbatim: state.message)
            }
        }
    }

    /// Pull-to-refresh: when viewing a specific feed, refresh just that feed;
    /// otherwise (a smart source like Unread/Today/All) refresh everything.
    private func refreshCurrent() async {
        if store.smartSelection == nil, !store.feedSelection.isEmpty {
            await store.refreshFeedsAndWait(ids: Array(store.feedSelection))
        } else {
            await store.refreshAllAndWait()
        }
    }

    private func row(_ article: Article) -> some View {
        ArticleRowView(
            article: article,
            store: store,
            translationBox: titleTranslator.box(for: article.id)
        )
    }
}

/// One article-list row, extracted into its own view so its observable reads
/// (feed title, category badges, offline index) register at row scope: a feed
/// or category change re-evaluates rows individually instead of forcing the
/// whole `ArticleList` body — and a translation update still touches only this
/// row via its `StateBox`.
private struct ArticleRowView: View {
    let article: Article
    let store: ReaderStore
    let translationBox: ListTitleTranslator.StateBox

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Title + its translation share a zero-spacing group so the collapsed
            // (height-zero) translation block leaves no gap above the summary.
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if !article.isRead {
                        Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                    }
                    Text(article.title)
                        .font(.headline)
                        .lineLimit(2)
                        .foregroundStyle(article.isRead ? .secondary : .primary)
                    if article.isStarred {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
                    }
                    if OfflineArticleStore.shared.isSaved(article.id) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(Text("Saved offline", bundle: .module))
                    }
                }
                // Shared leaf view observes ONLY this row's state box.
                ListTitleTranslationBlock(
                    title: article.title,
                    box: translationBox
                )
            }
            if !article.summary.isEmpty {
                Text(article.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            // Metadata + badges share a zero-spacing group so the collapsed
            // (height-zero) badge block leaves no gap below the metadata; the
            // block carries the spacing itself once it reveals.
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(store.feed(for: article.feedID)?.displayTitle ?? "")
                    Text("·")
                    RelativeTimeText(article.publishedAt)
                }
                .font(.caption)
                .foregroundStyle(.tertiary)

                CategoryBadgesBlock(
                    store.categories(forArticle: article),
                    topPadding: 4,
                    animatesReveal: !store.isBulkCategorizing
                )
            }
        }
    }
}
