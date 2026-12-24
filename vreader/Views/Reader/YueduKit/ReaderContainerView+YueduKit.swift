// Puts the Yuedu reading interface over the reader: the same pages, position, highlights and
// settings as the Asufot one, reached through Yuedu's own bars and panels.
// See docs/decisions/0005-two-reading-interfaces.md.
#if canImport(UIKit)
import SwiftUI

/// The panels Yuedu opens as sheets over the page.
enum YueduReaderPanel: String, Identifiable {
    case contents, marks, theme, customize
    var id: Self { self }
}

/// The reader's state that only this interface has.
@MainActor @Observable
final class YueduReaderState {
    var card = YueduBookCardState()
    var panel: YueduReaderPanel?
    /// Opened once the panel before it is gone; a sheet cannot replace another in place.
    var afterDismissal: (() -> Void)?
    var positions: ReaderBookPositions?
    let brightness = ReaderScreenBrightness()

    func close(then action: (() -> Void)? = nil) {
        afterDismissal = action
        panel = nil
    }
}

extension ReaderContainerView {
    @ToolbarContentBuilder
    var readerKitToolbar: some ToolbarContent {
        if interfaceKit == .yuedu { yueduTopBar } else { readerChromeOverlay }
    }

    // MARK: - Top bar and book card

    private var yueduTopBar: YueduReaderTopBar {
        YueduReaderTopBar(theme: settingsStore.theme, book: yueduBook,
            card: Binding(get: { yuedu.card }, set: { yuedu.card = $0 }),
            onBack: leaveReader)
    }

    private var yueduBook: YueduReaderBook {
        YueduReaderBook(
            item: book, title: book.title, author: book.author ?? "",
            sourceText: OnlineBookIdentity(fileURL: resolvedFileURL) == nil
                ? yueduReaderText("On this device") : yueduReaderText("Online"),
            formatText: book.format.uppercased(),
            progressText: yueduProgressText,
            readingTime: currentSessionDisplay,
            actions: yueduBookActions,
            onOpenDetail: { handleMoreMenuAction(.bookDetails) })
    }

    /// The chapter out of all of them; for a PDF the page, as its entries can share one.
    private var yueduProgressText: String? {
        if resolvedFingerprintFormat == .pdf {
            guard let page = currentLocator?.page, let pages = yueduPDFPageCount else { return nil }
            return "\((page + 1).formatted()) / \(pages.formatted())"
        }
        guard !tocEntries.isEmpty else { return nil }
        let chapter = yueduChapterIndex.map { $0 + 1 } ?? 0
        return "\(chapter.formatted()) / \(tocEntries.count.formatted())"
    }

    private var yueduBookActions: [YueduReaderAction] {
        var actions = [
            YueduReaderAction(id: "search", icon: "magnifyingglass", label: yueduReaderText("Search book")) {
                presentReadrSearch()
            },
            YueduReaderAction(id: "share", icon: "square.and.arrow.up", label: yueduReaderText("Share")) {
                handleMoreMenuAction(.shareBook)
            },
            YueduReaderAction(id: "export", icon: "square.and.pencil", label: yueduReaderText("Notes & export")) {
                handleMoreMenuAction(.exportAnnotations)
            },
        ]
        if CatalogTransientStore.isMarked(book.fingerprintKey) {
            actions.append(YueduReaderAction(id: "save", icon: "square.and.arrow.down",
                                             label: yueduReaderText("Save to library")) {
                CatalogTransientStore.unmark(book.fingerprintKey)
                NotificationCenter.default.post(name: .catalogBookSavedToLibrary, object: nil,
                    userInfo: ["fingerprintKey": book.fingerprintKey])
            })
        }
        return actions
    }

    // MARK: - Bottom bar

    var yueduInterface: some ViewModifier {
        YueduReaderInterface(kit: interfaceKit, isBarVisible: isChromeVisible, state: yuedu,
            panel: yueduPanelBinding, theme: settingsStore.theme,
            isBookmarked: yueduPageIsBookmarked,
            onPanelDismiss: {
                let next = yuedu.afterDismissal
                yuedu.afterDismissal = nil
                next?()
                finishReadrContentsDismissal()
            },
            bar: { yueduBottomBar(feed: $0) },
            panelContent: { yueduPanelContent($0) })
    }

    private var yueduPageIsBookmarked: Bool {
        guard let here = currentLocator else { return false }
        return bookmarkedPlaces.contains { ReaderBookmarks.marks($0, here) }
    }

    private var yueduChapterIndex: Int? {
        currentLocator.flatMap { ReaderChapterLookup.index(of: $0, in: tocEntries, spineHrefs: tocSpineHrefs) }
    }

    private func yueduGoToChapter(_ index: Int) {
        guard tocEntries.indices.contains(index) else { return }
        postReaderNavigation(tocEntries[index].locator)
    }

    private func yueduBottomBar(feed: ReaderProgressFeed?) -> YueduReaderBottomBar {
        let chapter = yueduChapterIndex
        let isListening = ttsService.state != .idle || narrationStart.isPreparing
        return YueduReaderBottomBar(
            theme: settingsStore.theme, feed: feed,
            canGoPrevChapter: (chapter ?? 0) > 0,
            canGoNextChapter: (chapter ?? -1) + 1 < tocEntries.count,
            chapterTitleForProgress: { yueduChapterTitle(at: $0, steps: feed?.discreteSteps) },
            isCurrentPageBookmarked: yueduPageIsBookmarked,
            onSearch: { presentReadrSearch() },
            onListen: readrShowsNarrationControl ? { startTTS() } : nil,
            isListening: isListening,
            onPrevChapter: { yueduGoToChapter((chapter ?? 0) - 1) },
            onNextChapter: { yueduGoToChapter((chapter ?? -1) + 1) },
            onOpenTOC: { yuedu.panel = .contents },
            onOpenTheme: { yuedu.panel = .theme },
            onToggleDarkMode: toggleYueduDarkMode,
            onOpenBookmarks: { yuedu.panel = .marks },
            onToggleBookmark: {
                guard let here = currentLocator, let store = persistenceActor else { return }
                Task { await ReaderBookmarks.toggle(at: here, bookKey: book.fingerprintKey, store: store) }
            },
            moreSections: yueduMoreSections)
    }

    /// Nil where the place under the thumb has no chapter name to show: a text file's slider runs
    /// over its current chapter.
    private func yueduChapterTitle(at progress: Double, steps: Int?) -> String? {
        guard let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey) else { return nil }
        let place: Locator
        switch resolvedFingerprintFormat {
        case .pdf:
            guard let pages = yueduPDFPageCount ?? steps, pages > 0 else { return nil }
            place = yueduPlace(fingerprint, page: PDFProgressHelper.pageForSeekValue(
                seekValue: progress, totalPages: pages))
        case .epub:
            guard !tocSpineHrefs.isEmpty else { return nil }
            let target = ReadiumBottomChromeSeek.target(fraction: progress, spineCount: tocSpineHrefs.count)
            place = yueduPlace(fingerprint, href: tocSpineHrefs[target.index])
        default:
            return nil
        }
        return ReaderChapterLookup.title(of: place, in: tocEntries, spineHrefs: tocSpineHrefs)
    }

    private func yueduPlace(_ book: DocumentFingerprint, href: String? = nil, page: Int? = nil) -> Locator {
        Locator(bookFingerprint: book, href: href, progression: nil, totalProgression: nil, cfi: nil,
                page: page, charOffsetUTF16: nil, charRangeStartUTF16: nil, charRangeEndUTF16: nil,
                textQuote: nil, textContextBefore: nil, textContextAfter: nil)
    }

    /// The dark theme, and back to the light theme it replaced.
    private func toggleYueduDarkMode() {
        let key = "readerInterfaceLightTheme"
        if settingsStore.theme.isDark {
            let light = UserDefaults.standard.string(forKey: key).flatMap(ReaderThemeV2.init(rawValue:))
            settingsStore.theme = light.flatMap { $0.isDark ? nil : $0 } ?? .paper
        } else {
            UserDefaults.standard.set(settingsStore.theme.rawValue, forKey: key)
            settingsStore.theme = .dark
        }
        saveYueduAppearanceForBook()
    }

    // MARK: - More

    private var yueduMoreSections: [[YueduReaderAction]] {
        // The rows and their notifications stay the host's, so each format answers them as before.
        let menu = readerMorePopoverOverlay(presentationGeneration: readrMorePresentationGeneration)
        func entry(_ row: ReaderMoreMenuRow, isOn: Bool? = nil) -> YueduReaderAction {
            YueduReaderAction(id: row.accessibilityIdentifier, icon: row.systemImage,
                              label: String(localized: String.LocalizationValue(row.label)), isOn: isOn) {
                NotificationCenter.default.post(menu.notification(for: row))
            }
        }
        var assistant = [YueduReaderAction(id: "assistant", icon: "sparkles",
                                           label: yueduReaderText("AI assistant")) {
            NotificationCenter.default.post(name: .readerOpenAI, object: nil)
        }]
        var page: [YueduReaderAction] = []
        for row in menu.resolvedRows {
            switch row {
            case .bilingual: assistant.append(entry(row, isOn: bilingualActive))
            case .translationSettings, .reTranslateChapter: assistant.append(entry(row))
            case .autoTurnPages where readrFormatCapabilities.contains(.autoPageTurn):
                page.append(entry(row, isOn: settingsStore.autoPageTurn))
            // Listening is a tool of the bar, and the rest are in the book card.
            case .autoTurnPages, .readAloud, .bookDetails, .shareBook, .exportAnnotations: break
            }
        }
        if resolvedFingerprintFormat == .pdf, !readrPDFReadingViewActive {
            page.append(YueduReaderAction(id: "thumbnails", icon: "rectangle.grid.1x2",
                label: yueduReaderText("Page thumbnails"), isOn: readerChromeShowsPDFThumbnails) {
                readerChromeShowsPDFThumbnails.toggle()
            })
        }
        return page.isEmpty ? [assistant] : [assistant, page]
    }

    // MARK: - Panels

    /// The reader's own routes open here too: a request for the contents or the appearance can
    /// come from anywhere in it.
    private var yueduPanelBinding: Binding<YueduReaderPanel?> {
        Binding {
            guard interfaceKit == .yuedu else { return nil }
            if let panel = yuedu.panel { return panel }
            if case .toc(let tab)? = annotationsRoute { return tab == .bookmarks ? .marks : .contents }
            return showSettings ? .theme : nil
        } set: { panel in
            yuedu.panel = panel
            guard panel == nil else { return }
            showSettings = false
            if case .toc? = annotationsRoute { annotationsRoute = nil }
        }
    }

    private func closeYueduPanel(then action: (() -> Void)? = nil) {
        yuedu.afterDismissal = action
        yueduPanelBinding.wrappedValue = nil
    }

    private var yueduCanPage: Bool {
        resolvedFingerprintFormat != .txt || nativeTextPagingAvailable
    }

    @ViewBuilder
    private func yueduPanelContent(_ panel: YueduReaderPanel) -> some View {
        switch panel {
        case .contents:
            YueduReaderContents(
                bookTitle: book.title, bookKey: book.fingerprintKey, entries: tocEntries, isLoaded: tocDidLoad,
                currentEntryID: yueduChapterIndex.map { tocEntries[$0].id },
                currentPage: currentLocator.flatMap(yueduPage), totalPages: yueduTotalPages, page: yueduPage,
                onSelect: { entry in
                    closeYueduPanel()
                    postReaderNavigation(entry.locator)
                },
                onSearchBook: { closeYueduPanel { presentReadrSearch() } },
                onDismiss: { closeYueduPanel() })
                .task { await loadYueduPositions() }
        case .marks:
            yueduMarks.task { await loadYueduPositions() }
        case .theme:
            YueduReaderThemePanel(
                store: settingsStore, canPage: yueduCanPage,
                allowsTypography: resolvedFingerprintFormat != .pdf || readrPDFReadingViewActive,
                onStartAutoRead: readrFormatCapabilities.contains(.autoPageTurn) && yueduCanPage ? {
                    closeYueduPanel()
                    settingsStore.epubLayout = .paged
                    settingsStore.autoPageTurn = true
                    withAnimation(.easeOut(duration: 0.2)) { isChromeVisible = false }
                } : nil,
                onCustomize: { closeYueduPanel { yuedu.panel = .customize } })
                .modifier(YueduBookAppearanceSync(store: settingsStore, save: saveYueduAppearanceForBook))
        case .customize:
            appearancePanel(nativePagingAvailable: resolvedFingerprintFormat == .txt ? nativeTextPagingAvailable : nil)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var yueduMarks: some View {
        let store = PersistenceActor(modelContainer: modelContext.container)
        let key = book.fingerprintKey
        return YueduMarksHost(make: {
            (BookmarkListViewModel(bookFingerprintKey: key, store: store),
             HighlightListViewModel(bookFingerprintKey: key, store: store, totalTextLengthUTF16: nil),
             AnnotationListViewModel(bookFingerprintKey: key, store: store))
        }) { bookmarks, highlights, notes in
            YueduReaderMarks(
                bookTitle: book.title, bookmarks: bookmarks, highlights: highlights, notes: notes,
                chapter: { ReaderChapterLookup.index(of: $0, in: tocEntries, spineHrefs: tocSpineHrefs) },
                chapterTitle: { tocEntries.indices.contains($0) ? tocEntries[$0].title : nil },
                page: yueduPage,
                excerpt: { await bookmarkExcerpt(at: $0) },
                onSelect: { mark in
                    closeYueduPanel()
                    if case .highlight(let record) = mark.source {
                        postReaderHighlightNavigation(record)
                    } else {
                        postReaderNavigation(mark.locator)
                    }
                },
                onSelectChapter: { index in
                    closeYueduPanel()
                    yueduGoToChapter(index)
                },
                onDismiss: { closeYueduPanel() })
        }
    }

    // MARK: - Pages

    private func yueduPage(_ locator: Locator) -> Int? {
        if let page = locator.page { return page + 1 }
        return yuedu.positions?.page(of: locator)
    }

    private var yueduTotalPages: Int? {
        resolvedFingerprintFormat == .pdf ? yueduPDFPageCount : yuedu.positions?.total
    }

    private var yueduPDFPageCount: Int? { pdfConnection?.pdfView?.document?.pageCount }

    private func loadYueduPositions() async {
        guard resolvedFingerprintFormat == .epub, yuedu.positions == nil else { return }
        yuedu.positions = await ReaderBookPositions.read(epub: resolvedFileURL, spineHrefs: tocSpineHrefs)
    }

    /// A book with an appearance of its own keeps it, whichever panel changed it.
    private func saveYueduAppearanceForBook() {
        let key = book.fingerprintKey, base = Self.perBookSettingsBaseURL
        guard PerBookSettingsStore.settings(for: key, baseURL: base)?.hasAppearanceOverride == true else { return }
        try? ReaderSettingsPanel.saveAppearance(of: settingsStore, for: key, baseURL: base)
    }
}

/// Keeps one set of view models while the page is open.
private struct YueduMarksHost<Content: View>: View {
    typealias Models = (BookmarkListViewModel, HighlightListViewModel, AnnotationListViewModel)
    let make: () -> Models
    @ViewBuilder let content: (BookmarkListViewModel, HighlightListViewModel, AnnotationListViewModel) -> Content
    @State private var models: Models?

    var body: some View {
        if let models {
            content(models.0, models.1, models.2)
        } else {
            ProgressView().onAppear { models = make() }
        }
    }
}

private struct YueduBookAppearanceSync: ViewModifier {
    let store: ReaderSettingsStore
    let save: () -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: store.typography) { save() }
            .onChange(of: store.theme) { save() }
    }
}

/// One modifier, because the reader's body is near the type checker's limit.
struct YueduReaderInterface<Bar: View, Panel: View>: ViewModifier {
    let kit: ReaderInterfaceKit
    let isBarVisible: Bool
    let state: YueduReaderState
    @Binding var panel: YueduReaderPanel?
    let theme: ReaderThemeV2
    let isBookmarked: Bool
    let onPanelDismiss: () -> Void
    let bar: (ReaderProgressFeed?) -> Bar
    @ViewBuilder let panelContent: (YueduReaderPanel) -> Panel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(\.readerInterfaceKit, kit)
            .overlay {
                if kit == .yuedu {
                    // At the page's right edge in either language, as upstream draws it.
                    YueduBookmarkRibbon(isBookmarked: isBookmarked)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .environment(\.layoutDirection, .leftToRight)
                        .ignoresSafeArea(edges: .top)
                }
            }
            .overlayPreferenceValue(ReaderProgressFeedKey.self, alignment: .bottom) { feed in
                if kit == .yuedu && isBarVisible {
                    bar(feed)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sheet(item: $panel, onDismiss: onPanelDismiss) { route in
                panelContent(route)
                    .environment(state.brightness)
                    .readrReaderScheme(theme)
            }
            .onAppear { state.brightness.refresh() }
            .onDisappear { state.brightness.restore() }
            .onChange(of: panel) { _, open in if open == .theme { state.brightness.refresh() } }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { state.brightness.resume() } else { state.brightness.pause() }
            }
    }
}
#endif
