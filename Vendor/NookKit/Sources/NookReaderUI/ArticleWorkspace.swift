// VRendar host boundary. The reader, list, search, coach marks, browser,
// haptic, feed-add, tab shell, iPad split view and settings are the upstream Nook
// components. This view owns only storage start-up, interface choice and size class.
import SwiftUI
import NookKit

/// Scene-owned presentation state survives a move between a native sidebar
/// tab and the compact Library tab. Nook still owns the library and articles.
@MainActor @Observable
public final class ArticleWorkspaceNavigation {
    var columns: NavigationSplitViewVisibility = .doubleColumn
    var pushedArticle: Article?
    var lastRegular = false
    public init() {}
    public var readingInCompact: Bool { !lastRegular && pushedArticle != nil }
}

@MainActor
public struct ArticleWorkspace: View {
    @AppStorage(ArticleInterface.storageKey) private var interface: ArticleInterface = .yuedu
    @State private var store = ReaderStore.shared
    @State private var tour = TourCoordinator()
    @State private var tabChrome = TabBarChrome()
    @State private var initialized = false
    @State private var errorText: String?
    @Bindable private var navigation: ArticleWorkspaceNavigation
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("autoRefreshEnabled") private var autoRefreshEnabled = false
    @AppStorage("markReadOnOpen") private var markReadOnOpen = true
    @AppStorage("markReadDelaySeconds") private var markReadDelaySeconds = 3
    private let onExitToLibrary: () -> Void

    public init(navigation: ArticleWorkspaceNavigation = ArticleWorkspaceNavigation(),
                onExitToLibrary: @escaping () -> Void) {
        self.navigation = navigation
        self.onExitToLibrary = onExitToLibrary
    }

    public var body: some View {
        if interface.presented == .netNewsWire {
            NetNewsWireWorkspace(store: store, onExitToLibrary: onExitToLibrary)
        } else {
            nookWorkspace
        }
    }

    private var nookWorkspace: some View {
        Group {
            if !initialized {
                ProgressView(String(localized: "Loading Articles", bundle: .module))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        Button(String(localized: "Library", bundle: .module), action: onExitToLibrary)
                            .padding()
                    }
            } else if sizeClass == .compact {
                CompactShell(store: store, navigation: navigation, onExitToLibrary: onExitToLibrary)
            } else {
                RegularShell(store: store, navigation: navigation, onExitToLibrary: onExitToLibrary)
            }
        }
        .onChange(of: sizeClass, initial: true) { _, next in
            guard let next else { return }
            if next == .compact && navigation.lastRegular {
                navigation.pushedArticle = store.selectedArticle
            } else if next == .regular && !navigation.lastRegular,
                      let article = navigation.pushedArticle, store.article(withID: article.id) != nil {
                store.selectedArticleID = article.id
            }
            navigation.lastRegular = next == .regular
        }
        .environment(tour)
        .environment(tabChrome)
        .tint(Color("AccentColor", bundle: .module))
        .task {
            await store.bootstrap()
            await store.configureLocalStorageIfNeeded()
            initialized = store.isStorageConfigured
            if !initialized {
                errorText = store.errorMessage ?? String(localized: "Could not open article storage.", bundle: .module)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { ImportProgressBanner(store: store) }
        // RootView.swift, 180-206: refresh on return when asked to, and never leave
        // read or star changes waiting in the save window.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                if autoRefreshEnabled { store.refreshOnActivation(honorThrottle: true) }
            case .background, .inactive:
                store.flushPendingShardSave()
            @unknown default:
                break
            }
        }
        // Mark-read dwell lives here on the always-present root, keyed on the
        // selected article, so it isn't cancelled by the detail column being
        // pushed/popped in the collapsed split view (iPad) or a tab's
        // navigation stack (iPhone).
        .task(id: store.selectedArticleID) {
            guard let id = store.selectedArticleID else { return }
            store.retainArticle(id: id)
            guard markReadOnOpen else { return }
            do {
                if markReadDelaySeconds > 0 {
                    try await Task.sleep(for: .seconds(Double(markReadDelaySeconds)))
                } else {
                    await Task.yield()
                }
                store.markArticleOpened(articleID: id)
            } catch {
                // Navigated away before the dwell completed — leave it unread.
            }
        }
        .alert(
            String(localized: "Something Went Wrong", bundle: .module),
            isPresented: Binding(
                get: { initialized && store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            ),
            presenting: store.errorMessage
        ) { _ in
            Button(String(localized: "OK", bundle: .module), role: .cancel) { store.errorMessage = nil }
        } message: { message in
            Text(message)
        }
        .alert(String(localized: "Articles", bundle: .module), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }
}

/// One URL entry sheet for the host's ReaderStore adapters.
struct ArticleSaveLinkSheet: View {
    let store: ReaderStore
    @Binding var showingAddLink: Bool
    @Binding var savedLink: Article?
    @State private var link = ""
    @State private var savingLink = false
    @State private var linkError: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField(text: $link) {
                    Text(verbatim: "https://example.com/article")
                }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .disabled(savingLink)
                    .accessibilityIdentifier("nookSaveArticleURL")
                    .onSubmit(saveLink)
                if savingLink { ProgressView() }
                if let linkError {
                    Text(linkError)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("nookSaveArticleError")
                }
            }
            .navigationTitle(Text("Save Web Article", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { showingAddLink = false }.disabled(savingLink)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save", bundle: .module), action: saveLink)
                        .disabled(savingLink || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("nookSaveArticleSubmit")
                }
            }
            .interactiveDismissDisabled(savingLink)
            .onChange(of: link) { _, _ in linkError = nil }
        }
    }

    private func saveLink() {
        let value = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !savingLink, !value.isEmpty else { return }
        savingLink = true
        linkError = nil
        Task { @MainActor in
            defer { savingLink = false }
            do {
                let id = try await store.saveLink(urlString: value)
                savedLink = store.article(withID: id)
                showingAddLink = false
            } catch {
                linkError = error.localizedDescription
            }
        }
    }

}
