#if canImport(UIKit)
import SwiftUI

extension TXTReaderContainerView {
    /// Capture at bridge configuration, before a selection can outlive its
    /// chapter. Unknown byte-backed chapter bounds never become a fake zero.
    var narrationChapterOrigin: Int? {
        guard let chapters = viewModel.chapterIndex?.chapters,
              chapters.indices.contains(viewModel.currentChapterIdx),
              chapters[viewModel.currentChapterIdx].globalStartUTF16 >= 0 else { return nil }
        return chapters[viewModel.currentChapterIdx].globalStartUTF16
    }

    /// Global speech positions are matched only against populated native
    /// chapter bounds. No byte-ratio estimate may become a highlight offset.
    @MainActor
    func updateNarrationHighlight() {
        guard let service = ttsService, service.state == .speaking,
              service.sourceContext.bookKey == viewModel.bookFingerprintKey,
              let offset = service.documentCursorUTF16,
              let coordinator = ttsHighlightCoordinator else { cancelNarrationFollow(); return }
        if viewModel.isChapterMode, !viewModel.isContinuousMode {
            let chapters = viewModel.chapterIndex?.chapters ?? []
            guard let target = chapters.firstIndex(where: { chapter in
                let end = chapter.globalStartUTF16.addingReportingOverflow(chapter.textLengthUTF16)
                return chapter.globalStartUTF16 >= 0 && chapter.textLengthUTF16 > 0
                    && !end.overflow && offset >= chapter.globalStartUTF16 && offset < end.partialValue
            }) else { coordinator.clearHighlight(); return }
            if target != viewModel.currentChapterIdx {
                followNarrationChapter(target)
                return
            }
            guard let text = viewModel.currentChapterText else { coordinator.clearHighlight(); return }
            coordinator.ensureConfigured(text: text, sourceOffset: chapters[target].globalStartUTF16)
        } else if let text = viewModel.textContent {
            coordinator.ensureConfigured(text: text, sourceOffset: 0)
        } else if let cursor = service.narration.cursor, let origin = cursor.context.documentOffsetUTF16 {
            coordinator.ensureConfigured(text: cursor.text, sourceOffset: origin)
        } else { coordinator.clearHighlight(); return }
        coordinator.updateHighlight(offset: offset)
    }

    @MainActor
    func cancelNarrationFollow() {
        ttsChapterFollowRequest = nil
        ttsChapterFollowIndex = nil
        ttsChapterFollowTask?.cancel()
        ttsChapterFollowTask = nil
        ttsHighlightCoordinator?.clearHighlight()
    }

    @MainActor
    private func followNarrationChapter(_ target: Int) {
        guard ttsChapterFollowIndex != target else { return }
        ttsChapterFollowTask?.cancel()
        let request = UUID()
        ttsChapterFollowRequest = request
        ttsChapterFollowIndex = target
        ttsHighlightCoordinator?.clearHighlight()
        ttsChapterFollowTask = Task { @MainActor in
            await viewModel.navigateToChapter(target)
            guard ttsChapterFollowRequest == request else { return }
            ttsChapterFollowTask = nil
            ttsChapterFollowIndex = nil
            ttsChapterFollowRequest = nil
            guard !Task.isCancelled, viewModel.currentChapterIdx == target else { return }
            updateNarrationHighlight()
        }
    }
}
#endif
