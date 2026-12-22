// Purpose: What reading an online book adds to the TXT reader: turning chapters while scrolling,
// and what to say while one is fetched or cannot be.
//
// Key decisions:
// - Paged reading crosses chapters by itself (TXTReaderContainerView+Paged). Scrolling shows one
//   chapter, so its end offers the next one.
// - Nothing here is shown for an ordinary text.
// - Listening reads the chapter on screen; at its end the next chapter is turned to and read on.
//
// @coordinates-with: TXTReaderContainerView.swift, TXTReaderViewModel.swift, OnlineBookTXTService.swift

#if canImport(UIKit)
import SwiftUI

extension TXTReaderContainerView {
    func registerOnlineNarration() {
        guard viewModel.opensOnline, let readerToken else { return }
        OnlineNarrationChapters.register(readerToken) { [viewModel] in
            guard let chapters = viewModel.chapterIndex?.chapters,
                  chapters.indices.contains(viewModel.currentChapterIdx),
                  let text = viewModel.currentChapterText else { return nil }
            let chapter = chapters[viewModel.currentChapterIdx]
            return .init(text: text, title: chapter.title, url: viewModel.currentOnlineChapterURL ?? "",
                         startUTF16: chapter.globalStartUTF16, localOffsetUTF16: viewModel.currentChapterLocalUTF16)
        }
    }

    /// Reading aloud reached the end of the chapter on screen: the next one is turned to and read
    /// from its start, as a book is read on. Stopping, or the end of the book, ends it.
    func continueOnlineNarration(after end: ReadrNarrationEnd?) {
        guard viewModel.opensOnline, let end, let service = ttsService, service.state == .idle,
              end.bookKey == viewModel.bookFingerprintKey, viewModel.hasNextChapter,
              let chapters = viewModel.chapterIndex?.chapters,
              chapters.indices.contains(viewModel.currentChapterIdx),
              let text = viewModel.currentChapterText,
              end.documentEndUTF16 == chapters[viewModel.currentChapterIdx].globalStartUTF16 + text.utf16.count
        else { return }
        let next = viewModel.currentChapterIdx + 1
        Task { @MainActor in
            await viewModel.navigateToChapter(next)
            // The reader may have been closed, or listening started elsewhere, meanwhile.
            guard viewModel.currentChapterIdx == next, service.state == .idle,
                  let readerToken, var chapter = OnlineNarrationChapters.chapter(for: readerToken) else { return }
            chapter = .init(text: chapter.text, title: chapter.title, url: chapter.url,
                            startUTF16: chapter.startUTF16, localOffsetUTF16: 0)
            guard let plan = try? ReadrNarrationSourceBuilder.onlineChapter(
                chapter, bookKey: viewModel.bookFingerprintKey, title: end.title ?? "") else { return }
            service.startSpeaking(text: plan.text, fromOffset: plan.fromOffset, context: plan.context)
        }
    }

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
            .onChange(of: ttsService?.lastNaturalEnd) { _, end in continueOnlineNarration(after: end) }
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
