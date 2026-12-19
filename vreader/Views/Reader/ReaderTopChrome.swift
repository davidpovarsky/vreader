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
    @Binding var showsPDFThumbnails: Bool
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
        if isPDFOriginal {
            FixedPageReaderControlsOverlay(onClose: onBack, isWide: isWide, contents: contentsButton,
                                           settings: appearanceButton)
        } else {
            ToolbarItem(placement: .topBarLeading) {
                action("Back to library", symbol: "chevron.backward",
                       identifier: ReaderTopChromeSlot.back.accessibilityIdentifier,
                       perform: onBack)
            }
        }
        ToolbarItemGroup(placement: .navigation) {
            if isWide && !isPDFOriginal {
                contentsButton
                bookmarkButton
            }
        }
        // The document title is the native navigationTitle (Readr source).
        // VReader's additional status actions remain native toolbar items.
        if bilingualActive, let language = bilingualLanguage, !language.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                bilingualStatus(language)
            }
        }
        if let onCatalogSave {
            ToolbarItem(placement: .primaryAction) {
                Button(action: onCatalogSave) {
                    Label("Save to Library", systemImage: "square.and.arrow.down")
                }
                .accessibilityIdentifier("catalogSaveToLibrary")
            }
        }
        if isWide {
            ToolbarItemGroup(placement: .primaryAction) {
                if !isPDFOriginal { searchButton }
                if !isPDFOriginal { appearanceButton }
                if canListen { listenButton }
                routeButton(.ai, symbol: "sparkles", title: "AI")
                routeButton(.notes, symbol: "highlighter", title: "Notes")
            }
        } else {
            ToolbarItemGroup(placement: .primaryAction) {
                if !isPDFOriginal { appearanceButton }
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
            }
        }
        // One native presentation owner survives mode and width changes.
        // Keep the existing More positions
        // without moving its popover binding between conditional toolbar branches.
        ToolbarItem(id: "reader.more", placement: morePlacement) {
            moreButton
        }
        // The host's extra PDF actions stay on the same native bar.
        if isPDFOriginal {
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
    private var morePlacement: ToolbarItemPlacement {
        if isWide { return .primaryAction }
        return isPDFOriginal ? .topBarLeading : .bottomBar
    }
    private var pdfNavigationPlacement: ToolbarItemPlacement {
        isWide ? .navigation : .bottomBar
    }
    private var pdfSearchPlacement: ToolbarItemPlacement {
        isWide ? .primaryAction : .bottomBar
    }

    @ViewBuilder
    private func bilingualStatus(_ language: String) -> some View {
        if let onBilingualPillTap {
            Button(action: onBilingualPillTap) { bilingualBadge(language) }
                .accessibilityIdentifier("readerBilingualPillButton")
        } else {
            bilingualBadge(language)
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
        .accessibilityLabel(showsPDFThumbnails ? Text("Hide page thumbnails") : Text("Show page thumbnails"))
        .accessibilityIdentifier("readerPDFThumbnailsButton")
        .accessibilityValue(showsPDFThumbnails ? Text("Shown") : Text("Hidden"))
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
        _ button: ReaderBottomChromeButton, symbol: String, title: LocalizedStringKey
    ) -> some View {
        action(title, symbol: symbol, identifier: button.accessibilityIdentifier,
               accent: button.isAccent) {
            NotificationCenter.default.post(
                name: ReaderBottomChrome.notification(for: button), object: nil)
        }
    }

    private func action(
        _ title: LocalizedStringKey, symbol: String, identifier: String,
        accent: Bool = false, perform: @escaping () -> Void
    ) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .foregroundStyle(accent ? palette.iris : palette.ink)
        }
        .accessibilityLabel(Text(title))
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

// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375, FixedPageReaderView.swift
// blob d3633f40ebcd15a5a7d7faafc29f26a1c7ca2613, lines 293–344. MPL-2.0.
// See docs/third-party/Yuedu-LICENSE.txt. The host already owns the navigation
// stack and its visibility, so expose the overlay as ToolbarContent. Use its
// existing TOC and settings presenters, including their actual popover anchors.
private struct FixedPageReaderControlsOverlay<Contents: View, Settings: View>: ToolbarContent {
    let onClose: () -> Void
    let isWide: Bool
    let contents: Contents
    let settings: Settings

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: onClose) {
                Label("Back to library", systemImage: "chevron.backward")
                    .labelStyle(.iconOnly)
            }
            .accessibilityIdentifier(ReaderTopChromeSlot.back.accessibilityIdentifier)
        }
        // Preserve the host’s six compact actions and space for the title.
        ToolbarItem(id: "pdf.toc", placement: isWide ? .topBarLeading : .bottomBar) { contents }
        ToolbarItem(placement: .topBarTrailing) { settings }
    }
}
