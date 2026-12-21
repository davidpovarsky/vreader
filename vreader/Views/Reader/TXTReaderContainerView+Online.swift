// Purpose: What reading an online book adds to the TXT reader: turning chapters while scrolling,
// and what to say while one is fetched or cannot be.
//
// Key decisions:
// - Paged reading crosses chapters by itself (TXTReaderContainerView+Paged). Scrolling shows one
//   chapter, so its end offers the next one.
// - Nothing here is shown for an ordinary text.
//
// @coordinates-with: TXTReaderContainerView.swift, TXTReaderViewModel.swift, OnlineBookTXTService.swift

#if canImport(UIKit)
import SwiftUI

extension TXTReaderContainerView {
    @ViewBuilder
    var onlineChapterOverlay: some View {
        if viewModel.opensOnline, let chapters = viewModel.chapterIndex?.chapters {
            VStack(spacing: DSSpacing.md) {
                Spacer()
                if viewModel.isFetchingChapter {
                    ProgressView(sourcesText("Loading the chapter…"))
                        .padding(DSSpacing.md)
                        .background(.regularMaterial, in: Capsule())
                } else if !isPagedMode, isChromeVisible || isNearChapterEnd, (ttsService?.state ?? .idle) == .idle {
                    chapterTurns
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.bottom, isChromeVisible ? Self.pagedBottomPadding : DSSpacing.xl)
            .onChange(of: viewModel.currentChapterIdx) { _, index in
                // Not while the book opens: then the text view restores the saved place itself.
                guard chapterAttrString != nil, chapters.indices.contains(index),
                      Self.chapterLocalScrollOffset(globalOffset: uiState.scrollToOffset,
                                                    chapterIndex: index, chapters: chapters) == nil else { return }
                // The place in it: its start after a turn, the same line when the list changed.
                uiState.scrollSnapToTop = true
                uiState.scrollToOffset = chapters[index].globalStartUTF16 + viewModel.currentChapterLocalUTF16
            }
            .alert(sourcesText("The chapter could not be loaded"), isPresented: Binding(
                get: { viewModel.failedChapter != nil },
                set: { if !$0 { viewModel.forgetFailedChapter() } }
            ), presenting: viewModel.failedChapter) { failed in
                Button("Retry") { Task { await viewModel.navigateToChapter(failed.index) } }
                Button("Cancel", role: .cancel) {}
            } message: { failed in
                Text(failed.reason)
            }
        }
    }

    /// The text view goes to its target again whenever its text is rebuilt. A chapter being rebuilt
    /// for a new font or theme has long been there, and the reader has moved on.
    func forgetReachedOnlineTarget() {
        guard viewModel.opensOnline else { return }
        if onlineBuiltChapter == viewModel.currentChapterIdx { uiState.scrollToOffset = nil }
        onlineBuiltChapter = viewModel.currentChapterIdx
    }

    /// The offset reported is that of the top line, so the end comes before the last of it; a
    /// chapter shorter than the screen is all end.
    private var isNearChapterEnd: Bool {
        let length = viewModel.currentChapterText?.utf16.count ?? 0
        return length < 1_200 || length - viewModel.currentChapterLocalUTF16 < 1_200
    }

    private var chapterTurns: some View {
        HStack(spacing: DSSpacing.md) {
            turn(sourcesText("Previous chapter"), isEnabled: viewModel.hasPreviousChapter, identifier: "onlinePreviousChapter") {
                await viewModel.previousChapter()
            }
            turn(sourcesText("Next chapter"), isEnabled: viewModel.hasNextChapter, identifier: "onlineNextChapter") {
                await viewModel.nextChapter()
            }
        }
    }

    private func turn(_ title: String, isEnabled: Bool, identifier: String,
                      action: @escaping @MainActor () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Text(title)
                .font(DSFont.subheadline.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: DSLayout.minimumTapTarget)
        }
        .buttonStyle(.plain)
        .background(.regularMaterial, in: Capsule())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityIdentifier(identifier)
    }
}
#endif
