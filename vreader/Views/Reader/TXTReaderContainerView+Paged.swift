// Purpose: TXT paged-mode rendering + cross-chapter page advance (Bug #284 /
// GH #1261). Splits the paged-layout wiring out of the (already large)
// `TXTReaderContainerView.swift` per rule 50 §9.
//
// Before this fix, TXT paged layout routed the current chapter into a
// scrollable `TXTTextViewBridge` (`chapterReaderContent`) and the
// `.readerNextPage` / `.readerPreviousPage` observers called
// `uiState.pageNavigator?.nextPage()` — but the navigator was never created
// (`updatePaginationIfNeeded` was dead code), so a TXT page-turn was a no-op
// and the reader could only cross a chapter boundary via the TOC.
//
// This extension wires the same `NativeTextPagedView` paged renderer that MD
// already uses (design reader-navigation.md §3), feeding it the CURRENT
// chapter's attributed string, and adds the cross-chapter advance the design
// specifies for paged mode (§2.2): the last-page→next-chapter and
// first-page→previous-chapter turns load the adjacent chapter and land on its
// first / last page respectively, clamping (bounce) at the document ends.
//
// Key decisions:
// - Pagination runs over the CURRENT chapter only (chapters are loaded lazily
//   by the VM); cross-chapter navigation reuses the VM's existing
//   `nextChapter()` / `previousChapter()` machinery, then re-paginates the
//   freshly loaded chapter and jumps to the landing page.
// - The boundary decision is the pure `TXTPagedChapterAdvance` seam — this
//   file only performs the async I/O + paginate + jump it dictates.
// - Position persistence stays in chapter-LOCAL coordinates (the VM converts
//   to global), matching the existing Paged-mode contract.
//
// @coordinates-with: TXTReaderContainerView.swift, TXTPagedChapterAdvance.swift,
//   NativeTextPagedView.swift, NativeTextPageNavigator.swift,
//   TextReaderUIState.swift, TXTReaderViewModel.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

extension TXTReaderContainerView {

    /// True when the reader is in paged layout AND has a chapter index to
    /// page through. Large files (chunked) keep scroll rendering — `isPagedMode`
    /// already excludes them.
    var isPagedChapterMode: Bool {
        isPagedMode && hasChapterDisplayForPaged
    }

    /// Mirror of the private `hasChapterDisplay` gate, re-derived here because
    /// the original is `private` to the main file. Paged rendering needs both a
    /// chapter index and loaded chapter text.
    private var hasChapterDisplayForPaged: Bool {
        viewModel.chapterIndex != nil && viewModel.currentChapterText != nil
    }

    // MARK: - Paged Chapter Content

    /// Renders the current chapter one page at a time via `NativeTextPagedView`,
    /// mirroring `MDReaderContainerView.pagedReaderContent`. Pagination is
    /// chrome-aware (design §3.1) and the per-page indicator de-duplicates with
    /// the bottom chrome's chapter label (design §3.2): it shows only when the
    /// chrome is hidden.
    @ViewBuilder
    func pagedChapterReaderContent(
        text: String,
        attributedText: NSAttributedString
    ) -> some View {
        let chapterHighlights = Self.chapterLocalHighlightRanges(
            persistedGlobalRanges: uiState.persistedHighlightRanges,
            tempGlobalRange: uiState.highlightRange,
            chapterIndex: viewModel.currentChapterIdx,
            chapters: viewModel.chapterIndex?.chapters ?? [])
        let chapterLookup = TXTChapterHighlightHelper.lookupForChapter(
            chapterIndex: viewModel.currentChapterIdx, chapters: viewModel.chapterIndex?.chapters ?? [],
            globalLookup: uiState.persistedHighlightLookup)
        ReaderViewportSurface(extent: .betweenBars, endsAtRegion: (ttsService?.state ?? .idle) != .idle) { _ in
        GeometryReader { proxy in
            let columns = ReadrPageSpread.columns(requested: settingsStore?.prefersFacingPages ?? false,
                layout: settingsStore?.epubLayout, width: proxy.size.width)
            VStack(spacing: 0) {
                if let nav = uiState.pageNavigator {
                    NativeTextPagedView(
                        navigator: nav,
                        fullText: attributedText.string,
                        fullAttributedText: attributedText,
                        config: settingsStore?.txtViewConfig ?? TXTViewConfig(),
                        currentPage: uiState.pagedCurrentPage,
                        pageTurnAnimation: settingsStore?.pageTurnAnimation ?? .none,
                        layout: settingsStore?.epubLayout,
                        columns: columns,
                        theme: settingsStore?.theme ?? .paper,
                        bilingualSegmentMap: bilingualSegmentMap,
                        persistedHighlights: Self.routePersisted(chapterHighlights.persisted, map: bilingualSegmentMap),
                        highlightLookup: Self.routeLookup(chapterLookup, map: bilingualSegmentMap),
                        temporaryHighlight: Self.routeNSRange(chapterHighlights.temp, map: bilingualSegmentMap),
                        highlightNonce: uiState.highlightNonce,
                        onTemporaryHighlightCleared: { [weak uiState] in uiState?.highlightRange = nil },
                        sourceDocumentOffsetUTF16: narrationChapterOrigin,
                        readerToken: readerToken
                    )
                } else {
                    // Navigator not built yet (first render before paginate).
                    Color.clear
                }
            }
            .padding(.bottom, Self.pagedBottomPadding)
            // Inside the reserved band, so it takes no height from the page.
            .overlay(alignment: .bottom) {
                if let nav = uiState.pageNavigator, nav.totalPages > 0, !isChromeVisible {
                    Text(nav.pageDisplayLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary.opacity(0.6))
                        .padding(.bottom, 4)
                        .accessibilityIdentifier("txtPageIndicator")
                }
            }
            .onAppear {
                repaginatePagedChapter(
                    viewportSize: Self.paginatorViewportSize(
                        proxy: proxy.size, columns: columns,
                        fontSize: settingsStore?.txtViewConfig.fontSize ?? 18
                    ), columns: columns
                )
            }
            .onChange(of: proxy.size) { _, newSize in
                repaginatePagedChapter(
                    viewportSize: Self.paginatorViewportSize(
                        proxy: newSize, columns: columns,
                        fontSize: settingsStore?.txtViewConfig.fontSize ?? 18
                    ), columns: columns
                )
            }
            // Bug #284 / GH #1261: re-paginate when the chapter's attributed
            // string changes. A cross-chapter page-turn loads a new chapter
            // (changing `attributedText`) WITHOUT changing the GeometryReader's
            // geometry, so no layout pass would drive a fresh paginate; this
            // reuses the measured viewport and applies the queued
            // `pendingPagedLanding` (first/last page of the new chapter). Also
            // covers font/theme rebuilds within a chapter.
            .onChange(of: attributedText) { _, _ in
                repaginatePagedChapter(
                    viewportSize: Self.paginatorViewportSize(
                        proxy: proxy.size, columns: columns,
                        fontSize: settingsStore?.txtViewConfig.fontSize ?? 18
                    ), columns: columns
                )
            }
            .onChange(of: columns) { _, count in
                repaginatePagedChapter(viewportSize: Self.paginatorViewportSize(
                    proxy: proxy.size, columns: count,
                    fontSize: settingsStore?.txtViewConfig.fontSize ?? 18), columns: count)
            }
            .onChange(of: uiState.scrollToOffset) { _, globalOffset in
                guard let local = Self.chapterLocalScrollOffset(globalOffset: globalOffset,
                    chapterIndex: viewModel.currentChapterIdx,
                    chapters: viewModel.chapterIndex?.chapters ?? []) else { return }
                let display = pagedDisplayOffset(sourceOffset: local)
                uiState.pageNavigator?.jumpToOffset(utf16Offset: display)
                syncPagedSourcePosition()
            }
        }
        .modifier(PagedChapterTitleRoom(facingRequested: settingsStore?.prefersFacingPages ?? false,
                                        layout: settingsStore?.epubLayout))
        }
        .accessibilityIdentifier("txtReaderPagedChapterContent")
    }

    // MARK: - Pagination

    /// (Re)paginates the current chapter's attributed string for the paged
    /// renderer. Runs on first appearance, on viewport changes, and after a
    /// cross-chapter load (driven from the main file's `.task(id:)` via the
    /// chapter attrString change).
    ///
    /// Codex Gate-4 Round-1 (High #1 + #2): a queued `pendingPagedLanding` is
    /// applied ONLY when its `targetChapterIndex` matches the chapter the view
    /// model has actually loaded. A landing whose target does not match the
    /// current chapter (a failed/aborted load, or an intermediate chapter from
    /// a rapid double-tap) is left queued — it is never mis-applied to the
    /// wrong chapter, and the matching rebuild consumes it when it arrives.
    func repaginatePagedChapter(viewportSize: CGSize, columns: Int = 1) {
        guard isPagedChapterMode, let attrStr = chapterAttrString else { return }

        let landingMatchesCurrentChapter =
            pendingPagedLanding?.targetChapterIndex == viewModel.currentChapterIdx

        let nav = uiState.pageNavigator ?? NativeTextPageNavigator()
        uiState.pagedSourceMap = bilingualSegmentMap
        let sourceAnchor = uiState.pageNavigator == nil
            ? (layoutHandoff.restoreOffset ?? initialRestoreOffset ?? viewModel.currentChapterLocalUTF16)
            : viewModel.currentChapterLocalUTF16
        nav.configureSpread(columns: columns)
        nav.paginateAttributed(attributedText: attrStr, viewportSize: viewportSize)
        nav.jumpToOffset(utf16Offset: pagedDisplayOffset(sourceOffset: sourceAnchor))

        // First-paginate of the INITIAL chapter restores the saved local
        // offset. Gated on no pending cross-chapter landing so a queued cross
        // never also applies the restore offset.
        if uiState.pageNavigator == nil, pendingPagedLanding == nil,
           let offset = layoutHandoff.restoreOffset ?? initialRestoreOffset {
            nav.jumpToOffset(utf16Offset: pagedDisplayOffset(sourceOffset: offset))
        }
        uiState.pageNavigator = nav

        // Apply the queued landing only for the chapter it targeted.
        if let landing = pendingPagedLanding, landingMatchesCurrentChapter {
            let page: Int
            switch landing.edge {
            case .firstPage:
                page = TXTPagedChapterAdvance.landingPageForwardCross(newTotalPages: nav.totalPages)
            case .lastPage:
                page = TXTPagedChapterAdvance.landingPageBackwardCross(newTotalPages: nav.totalPages)
            }
            nav.jumpToPage(page)
            pendingPagedLanding = nil
        }

        syncPagedSourcePosition()
    }

    /// Pagination uses the composed display; persistence remains in source
    /// chapter coordinates, just like the scrolling bridge's existing adapter.
    private func pagedDisplayOffset(sourceOffset: Int) -> Int {
        guard bilingualSegmentMap.sourceLength != bilingualSegmentMap.displayLength else { return sourceOffset }
        return BilingualOffsetRouter.displayOffset(forSourceOffset: sourceOffset, map: bilingualSegmentMap)
    }

    func syncPagedSourcePosition() {
        guard let display = uiState.syncPagedState() else { return }
        let source = bilingualSegmentMap.sourceLength == bilingualSegmentMap.displayLength ? display
            : BilingualTXTBridgeDelegateAdapter.routeDisplayPositionToSource(
                displayOffset: display, map: bilingualSegmentMap)
        viewModel.updateScrollPosition(charOffsetUTF16: source)
    }

    // MARK: - Cross-chapter advance

    /// Handles `.readerNextPage` in paged chapter mode. Within-chapter turns
    /// delegate to the navigator; a last-page turn loads the next chapter (then
    /// the `.task(id:)` rebuild re-paginates and the matching
    /// `pendingPagedLanding` lands on its first page); a last-page-of-last-
    /// chapter turn clamps (bounce).
    ///
    /// Codex Gate-4 Round-1 (High #1 + #2): the landing carries its target
    /// chapter index and is OVERWRITTEN on each cross (never silently stacked).
    /// Application is gated by `targetChapterIndex == currentChapterIdx` in
    /// `repaginatePagedChapter`, so a failed load (index unchanged → no match,
    /// and no hard in-flight latch to deadlock) or an intermediate chapter from
    /// a rapid tap never consumes a landing meant for a different chapter. A
    /// rapid double-tap advancing two chapters is intended (two taps = two
    /// turns); each landing is consumed only by its own target's rebuild.
    func handlePagedNextPage() {
        guard isPagedChapterMode, !viewModel.isChangingReadingLayout else { return }
        let nav = uiState.pageNavigator
        let decision = TXTPagedChapterAdvance.next(
            currentPage: nav?.visiblePageIndices.last ?? 0,
            totalPages: nav?.totalPages ?? 0,
            hasNextChapter: viewModel.hasNextChapter
        )
        switch decision {
        case .withinChapter:
            nav?.nextPage()
            syncPagedSourcePosition()
        case .crossToNextChapter:
            pendingPagedLanding = TXTPagedLanding(
                targetChapterIndex: viewModel.currentChapterIdx + 1, edge: .firstPage
            )
            Task { await viewModel.nextChapter() }
        case .clampAtDocumentEnd, .clampAtDocumentStart:
            break // Bounce / no-op at the boundary.
        case .crossToPreviousChapter:
            break // unreachable for a forward turn
        }
        uiState.autoPageTurner?.pause()
    }

    /// Handles `.readerPreviousPage` in paged chapter mode. Symmetric to
    /// `handlePagedNextPage`: a first-page turn loads the previous chapter and
    /// lands on its last page; a first-page-of-first-chapter turn clamps.
    func handlePagedPreviousPage() {
        guard isPagedChapterMode, !viewModel.isChangingReadingLayout else { return }
        let nav = uiState.pageNavigator
        let decision = TXTPagedChapterAdvance.previous(
            currentPage: nav?.visiblePageIndices.first ?? 0,
            totalPages: nav?.totalPages ?? 0,
            hasPreviousChapter: viewModel.hasPreviousChapter
        )
        switch decision {
        case .withinChapter:
            nav?.previousPage()
            syncPagedSourcePosition()
        case .crossToPreviousChapter:
            pendingPagedLanding = TXTPagedLanding(
                targetChapterIndex: viewModel.currentChapterIdx - 1, edge: .lastPage
            )
            Task { await viewModel.previousChapter() }
        case .clampAtDocumentStart, .clampAtDocumentEnd:
            break
        case .crossToNextChapter:
            break // unreachable for a backward turn
        }
        uiState.autoPageTurner?.pause()
    }

    // MARK: - Viewport helpers
    //
    // Mirror `MDReaderContainerView`'s extracted `static` formulas (design
    // §3.1 / §3.2) so the paginator's `NSTextContainer` is sized to the
    // renderer's actual interior box. Duplicated rather than shared because
    // the two containers are independent value types; the formula is identical
    // and locked by `TXTReaderContainerViewPagedLayoutTests`.

    /// The page reserves the bars' room at all times. Showing or hiding them
    /// must not repaginate, which would change the text on the page.
    static let pagedBottomPadding: CGFloat = 128 + 8

    /// Room above a page for the chapter's title, which shows with the bars. The margin of facing
    /// pages is already deeper than the title; a single page's is not, and its first line was
    /// under the title. Constant, for the same reason as the bars' room.
    static func pagedTitleRoom(columns: Int) -> CGFloat {
        max(ChapterTitleOverlay.reservedHeight - ReadrPageSpread.topInset(columns: columns), 0)
    }

    /// Effective per-page viewport: proxy minus the constant bottom reservation
    /// and the paged textView's `textContainerInset` on both axes.
    static func paginatorViewportSize(proxy: CGSize,
                                     columns: Int = 1, fontSize: CGFloat = 18) -> CGSize {
        let width = ReadrPageSpread.textWidth(available: proxy.width, columns: columns, fontSize: fontSize)
        let height = max(proxy.height - pagedBottomPadding
                         - ReadrPageSpread.topInset(columns: columns)
                         - ReadrPageSpread.bottomInset(columns: columns), 1)
        return CGSize(width: width, height: height)
    }
}

/// Applied around the reader that measures the page, so the paginator gets the height that is left.
private struct PagedChapterTitleRoom: ViewModifier {
    let facingRequested: Bool
    let layout: EPUBLayoutPreference?

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            content.padding(.top, TXTReaderContainerView.pagedTitleRoom(columns: ReadrPageSpread.columns(
                requested: facingRequested, layout: layout, width: proxy.size.width)))
        }
    }
}
#endif
