// Readr's native reader toolbar, adapted to VReader's complete action set.
// Reference: readr-ai/readr acfa21a, App/Views/ReaderView.swift toolbarContent.
// Wide detail columns put navigation and reading tools in native top groups;
// narrow columns keep Appearance/Notes above and the remaining tools below.
// UIKit owns grouping, safe areas, window controls and popover anchoring.
// Every existing VReader action identifier and callback is retained.

import SwiftUI

struct ReaderTopChrome: ToolbarContent {
    let theme: ReaderThemeV2
    let title: String
    let bookmarked: Bool
    @Binding var moreActive: Bool
    @Binding var morePresentationGeneration: UInt64
    @Binding var appearanceActive: Bool
    @Binding var searchActive: Bool
    @Binding var contentsRoute: AnnotationsSheetRoute?
    let isWide: Bool
    var isPDF: Bool = false
    var pdfShowsOriginalPages = true
    @AppStorage(ReadrPDFPreferences.thumbnailsKey) private var showsPDFThumbnails = false
    let canListen: Bool
    let isListening: Bool
    let bilingualActive: Bool
    let bilingualLanguage: String?
    let onBilingualPillTap: (() -> Void)?
    let onCatalogSave: (() -> Void)?
    let onBack: () -> Void
    let onSearch: () -> Void
    let onBookmark: () -> Void
    let onMore: () -> Void
    let onListen: () -> Void
    let moreMenu: (UInt64) -> ReaderMorePopover
    let appearancePanel: () -> ReaderSettingsPanel
    // Type erasure is limited to these two presentation boundaries. Keeping
    // the toolbar non-generic preserves its existing pure presentation API.
    let searchPanel: () -> AnyView
    let contentsPanel: (AnnotationsSheetRoute) -> AnyView
    let onContentsDismiss: @MainActor () -> Void
    let onMoreDismiss: @MainActor (UInt64) -> Void

    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    // Port of Readr acfa21a0 ReaderView.toolbarContent and
    // PDFReaderView.toolbarItems (MIT, docs/readr-ui/READR_NOTICE.md).
    // Keep the native groups themselves; do not wrap their buttons in HStack.
    // The 1051–1053 layout loop preceded the non-observable coordinator
    // cache and local color-scheme fix in cf3c591. Native runtime acceptance
    // is required before replacing the previously shipped fallback.
    @ToolbarContentBuilder
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            action("Back to library", symbol: "chevron.backward",
                   identifier: ReaderTopChromeSlot.back.accessibilityIdentifier,
                   perform: onBack)
        }
        ToolbarItemGroup(placement: .navigation) {
            if isWide && !isPDFOriginal {
                contentsButton
                bookmarkButton
            }
        }
        ToolbarItem(placement: .principal) {
            titleAndStatus
        }
        if isWide {
            ToolbarItemGroup(placement: .primaryAction) {
                if !isPDFOriginal { searchButton }
                appearanceButton
                if canListen { listenButton }
                routeButton(.ai, symbol: "sparkles", title: "AI")
                routeButton(.notes, symbol: "highlighter", title: "Notes")
            }
            // VReader-only action remains available, separately from Readr's
            // primary group. The native toolbar owns layout and overflow.
            ToolbarItem(placement: .primaryAction) { moreButton }
        } else {
            ToolbarItemGroup(placement: .primaryAction) {
                appearanceButton
                routeButton(.notes, symbol: "highlighter", title: "Notes")
            }
            ToolbarItemGroup(placement: .bottomBar) {
                if !isPDFOriginal {
                    contentsButton
                    bookmarkButton
                    Spacer()
                    searchButton
                } else {
                    Spacer()
                }
                if canListen { listenButton }
                routeButton(.ai, symbol: "sparkles", title: "AI")
                moreButton
            }
        }
        // Source PDFReaderView supplies its four actual ToolbarItems, not a
        // hand-built PDF button strip. Retain the original placement rules.
        if isPDFOriginal {
            ToolbarItem(id: "pdf.toc", placement: pdfNavigationPlacement) {
                contentsButton
            }
            ToolbarItem(id: "pdf.thumbnails", placement: pdfNavigationPlacement) {
                thumbnailsButton
            }
            ToolbarItem(id: "pdf.bookmark", placement: pdfNavigationPlacement) {
                bookmarkButton
            }
            ToolbarItem(id: "pdf.search", placement: pdfSearchPlacement) {
                searchButton
            }
        }
    }

    private var isPDFOriginal: Bool { isPDF && pdfShowsOriginalPages }
    private var pdfNavigationPlacement: ToolbarItemPlacement {
        isWide ? .navigation : .bottomBar
    }
    private var pdfSearchPlacement: ToolbarItemPlacement {
        isWide ? .primaryAction : .bottomBar
    }

    private var titleAndStatus: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.headline)
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(-1)
                .accessibilityIdentifier(ReaderTopChromeSlot.title.accessibilityIdentifier)
            if Self.shouldShowBilingualPill(
                bilingualActive: bilingualActive, bilingualLanguage: bilingualLanguage
            ), let language = bilingualLanguage {
                if let onBilingualPillTap {
                    Button(action: onBilingualPillTap) { bilingualBadge(language) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("readerBilingualPillButton")
                } else {
                    bilingualBadge(language)
                }
            }
            if let onCatalogSave {
                Button(action: onCatalogSave) {
                    Image(systemName: "square.and.arrow.down")
                        .foregroundStyle(palette.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Save to Library")
                .accessibilityIdentifier("catalogSaveToLibrary")
            }
        }
    }

    @ViewBuilder
    private func bilingualBadge(_ language: String) -> some View {
        if isWide {
            BilingualPill(theme: theme, language: Self.resolvedPillLanguage(for: language))
                .frame(minHeight: 44)
        } else {
            Image(systemName: "character.bubble")
                .foregroundStyle(palette.iris)
                .frame(width: 44, height: 44)
                .accessibilityLabel("Bilingual reading on, target language \(Self.resolvedPillLanguage(for: language))")
                .accessibilityIdentifier(BilingualPill.accessibilityIdentifier)
        }
    }

    private var searchButton: some View {
        action("Search in book", symbol: "magnifyingglass",
               identifier: ReaderTopChromeSlot.search.accessibilityIdentifier,
               perform: onSearch)
            .modifier(ReadrSearchPanelPresentation(
                isPresented: $searchActive, theme: theme, panel: searchPanel, isPDF: isPDF))
            .keyboardShortcut("f", modifiers: .command)
    }

    private var contentsButton: some View {
        routeButton(.contents, symbol: "list.bullet", title: "Contents")
            .modifier(ReadrContentsPanelPresentation(
                route: $contentsRoute, theme: theme,
                panel: contentsPanel, onDismiss: onContentsDismiss,
                usesMeasuredPDFHeight: isPDFOriginal))
    }

    private var bookmarkButton: some View {
        action(bookmarked ? "Remove bookmark" : "Add bookmark",
               symbol: bookmarked ? "bookmark.fill" : "bookmark",
               identifier: ReaderTopChromeSlot.bookmark.accessibilityIdentifier,
               perform: onBookmark)
            .keyboardShortcut("d", modifiers: .command)
    }

    private var thumbnailsButton: some View {
        Toggle(isOn: $showsPDFThumbnails) {
            Label("Thumbnails", systemImage: "rectangle.grid.1x2")
        }
        .toggleStyle(.button)
        .help("Show page thumbnails")
        .accessibilityLabel(showsPDFThumbnails ? "Hide page thumbnails" : "Show page thumbnails")
        .accessibilityIdentifier("readerPDFThumbnailsButton")
        .accessibilityValue(showsPDFThumbnails ? "Shown" : "Hidden")
    }

    private var listenButton: some View {
        action(isListening ? "Stop listening" : "Read aloud",
               symbol: isListening ? "headphones.circle.fill" : "headphones",
               identifier: "readerListenButton", perform: onListen)
            .keyboardShortcut("l", modifiers: [.command, .shift])
    }

    private var moreButton: some View {
        action("More", symbol: "ellipsis",
               identifier: ReaderTopChromeSlot.more.accessibilityIdentifier,
               perform: onMore)
            .modifier(ReadrMorePanelPresentation(
                isPresented: $moreActive,
                generation: $morePresentationGeneration,
                theme: theme, panel: moreMenu, onDismiss: onMoreDismiss))
    }

    private var appearanceButton: some View {
        routeButton(.display, symbol: "textformat.size", title: "Display")
            .popover(isPresented: $appearanceActive) {
                appearancePanel()
                    // Readr anchors Appearance to Aa on iPad; iPhone adapts
                    // it to a sheet. VReader's additional controls scroll
                    // inside the same surface and remain fully available.
                    .frame(width: UIDevice.current.userInterfaceIdiom == .pad ? 320 : nil)
            }
    }

    private func routeButton(
        _ button: ReaderBottomChromeButton, symbol: String, title: String
    ) -> some View {
        action(title, symbol: symbol, identifier: button.accessibilityIdentifier,
               accent: button.isAccent) {
            NotificationCenter.default.post(
                name: ReaderBottomChrome.notification(for: button), object: nil)
        }
    }

    private func action(
        _ title: String, symbol: String, identifier: String,
        accent: Bool = false, perform: @escaping () -> Void
    ) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .foregroundStyle(accent ? palette.iris : palette.ink)
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }

    // Existing pure presentation predicates remain shared with their tests.
    static func shouldShowBilingualPill(
        bilingualActive: Bool, bilingualLanguage: String?
    ) -> Bool {
        guard bilingualActive else { return false }
        guard let key = bilingualLanguage, !key.isEmpty else { return false }
        return true
    }

    static func resolvedPillLanguage(for language: String) -> String {
        BilingualLanguage.findOrDefault(key: language).key
    }
}
