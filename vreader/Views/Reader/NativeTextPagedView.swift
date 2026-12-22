// Existing TextKit pages, presented as one page or a native facing spread.
// Page-local selection is composed through the same TXT/MD source map.
#if canImport(UIKit)
import SwiftUI
import UIKit
import NaturalLanguage

struct NativeTextPagedView: UIViewRepresentable {
    let navigator: NativeTextPageNavigator
    let fullText: String
    let fullAttributedText: NSAttributedString?
    let config: TXTViewConfig
    let currentPage: Int
    let pageTurnAnimation: PageTurnAnimation
    var layout: EPUBLayoutPreference? = nil
    var columns: Int = 1
    var theme: ReaderThemeV2 = .paper
    var bilingualSegmentMap: BilingualDisplaySegmentMap = .identity(sourceLength: 0)
    var persistedHighlights: [PaintedHighlight] = []
    var highlightLookup: [PersistedHighlightLookupEntry] = []
    var temporaryHighlight: NSRange? = nil
    var highlightNonce = 0
    var onTemporaryHighlightCleared: (() -> Void)? = nil
    var sourceDocumentOffsetUTF16: Int? = nil
    var readerToken: UUID? = nil
    var allowsTextSelection = true
    var onSelectionRequest: ((TextSelectionInfo, UUID) -> Void)? = nil

    func makeUIView(context: Context) -> NativePagedContainer {
        let container = NativePagedContainer()
        container.accessibilityIdentifier = "nativeTextPagedView"
        update(container, coordinator: context.coordinator)
        return container
    }

    func updateUIView(_ container: NativePagedContainer, context: Context) {
        let coordinator = context.coordinator
        if coordinator.lastPage >= 0, coordinator.lastPage != currentPage {
            container.animatePageChange(animation: pageTurnAnimation,
                direction: currentPage > coordinator.lastPage ? .forward : .backward) {
                    update(container, coordinator: coordinator)
                }
        } else {
            update(container, coordinator: coordinator)
        }
    }

    static func dismantleUIView(_ container: NativePagedContainer, coordinator: Coordinator) {
        coordinator.selections.forEach { $0.invalidate(deferPresentationDismissal: true) }
        coordinator.cancelTransient()
        container.textView.delegate = nil
        container.secondTextView.delegate = nil
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func update(_ container: NativePagedContainer, coordinator: Coordinator) {
        container.pagedLayout = layout
        container.readerToken = readerToken
        container.columns = columns
        container.isRTL = coordinator.direction(for: fullText)
        container.spine.backgroundColor = UIColor(ReadrPalette(theme: theme).line).withAlphaComponent(0.5)
        container.applyConfig(config)
        container.onTemporaryHighlightCleared = onTemporaryHighlightCleared
        coordinator.updateTransient(range: temporaryHighlight, nonce: highlightNonce,
            container: container, onClear: onTemporaryHighlightCleared)
        let indices = ReadrPageSpread.indices(containing: currentPage,
            total: navigator.totalPages, columns: columns)
        for (slot, textView) in [container.textView, container.secondTextView].enumerated() {
            let range = slot < indices.count ? navigator.charRange(at: indices[slot]) : nil
            let validRange = range ?? NSRange(location: 0, length: 0)
            let selection = coordinator.selections[slot]
            let originChanged = selection.documentBaseOffsetUTF16 != sourceDocumentOffsetUTF16
                || selection.readerToken != readerToken
            selection.configure(text: fullText, pageRange: validRange, map: bilingualSegmentMap,
                documentBaseOffsetUTF16: sourceDocumentOffsetUTF16, readerToken: readerToken,
                allowsTextSelection: allowsTextSelection, onSelectionRequest: onSelectionRequest)
            Self.applySelectionPolicy(allowsTextSelection, to: textView, selection: selection)
            if originChanged {
                textView.isReplacingText = true
                textView.selectedRange = NSRange(location: 0, length: 0)
                textView.isReplacingText = false
            }
            textView.delegate = selection
            let pageText: NSAttributedString
            if let range, NSMaxRange(range) <= (fullText as NSString).length {
                if let fullAttributedText, NSMaxRange(range) <= fullAttributedText.length {
                    pageText = Self.pageSlice(fullAttributedText, range: range)
                } else {
                    let font = config.fontName.flatMap { UIFont(name: $0, size: config.fontSize) }
                        ?? .systemFont(ofSize: config.fontSize)
                    let plain = NSMutableAttributedString(
                        string: (fullText as NSString).substring(with: range),
                        attributes: [.font: font, .foregroundColor: config.textColor])
                    ReaderParagraphDirection.apply(to: plain)
                    pageText = plain
                }
            } else {
                pageText = NSAttributedString(string: "")
            }
            // Highlight-only updates never mutate text storage or native selection.
            // Comparing with `attributedText` found a difference in every update, so opening
            // the selection's More menu cleared the selection and closed its own card.
            if !textView.updateSourceText(pageText) {
                selection.invalidate(deferPresentationDismissal: true)
            }
            textView.accessibilityElementsHidden = range == nil
            let painted = persistedHighlights.compactMap { item -> PaintedHighlight? in
                guard let local = Self.localIntersection(item.range, page: validRange) else { return nil }
                return PaintedHighlight(range: local, colorName: item.colorName)
            }
            let lookup = highlightLookup.compactMap { item -> PersistedHighlightLookupEntry? in
                guard let local = Self.localIntersection(item.range, page: validRange) else { return nil }
                return PersistedHighlightLookupEntry(id: item.id, range: local, hasNote: item.hasNote)
            }
            container.highlightLookups[slot] = lookup
            textView.setHighlightRanges(persisted: painted,
                active: temporaryHighlight.flatMap { Self.localIntersection($0, page: validRange) })
        }
        coordinator.lastPage = currentPage
        container.setNeedsLayout()
    }

    static func applySelectionPolicy(_ allowed: Bool, to view: HighlightableTextView,
                                     selection: ReadrNativePageSelection) {
        if !allowed {
            selection.invalidate(deferPresentationDismissal: true)
            let replacing = view.isReplacingText
            view.isReplacingText = true
            view.selectedRange = NSRange(location: 0, length: 0)
            view.isReplacingText = replacing
        }
        view.isSelectable = allowed
    }

    /// The paginator flows one paragraph through several text containers.
    /// A standalone UITextView slice must not re-apply its opening drop-cap
    /// indent or paragraph spacing before a continuation. Keep all characters,
    /// offsets and later paragraph styles exactly as they are in the source.
    static func pageSlice(_ attributed: NSAttributedString, range: NSRange) -> NSAttributedString {
        let slice = NSMutableAttributedString(attributedString: attributed.attributedSubstring(from: range))
        guard range.length > 0, range.location > 0 else { return slice }
        let source = attributed.string as NSString
        let paragraph = source.paragraphRange(for: NSRange(location: range.location, length: 0))
        guard paragraph.location < range.location,
              let original = slice.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle,
              let continuation = original.mutableCopy() as? NSMutableParagraphStyle else { return slice }
        continuation.firstLineHeadIndent = continuation.headIndent
        continuation.paragraphSpacingBefore = 0
        let firstParagraph = (slice.string as NSString).paragraphRange(for: NSRange(location: 0, length: 0))
        slice.addAttribute(.paragraphStyle, value: continuation, range: firstParagraph)
        return slice
    }

    static func localIntersection(_ range: NSRange, page: NSRange) -> NSRange? {
        guard range.location != NSNotFound, range.location >= 0, range.length > 0,
              page.location >= 0, page.length > 0 else { return nil }
        let intersection = NSIntersectionRange(range, page)
        guard intersection.length > 0 else { return nil }
        return NSRange(location: intersection.location - page.location, length: intersection.length)
    }

    @MainActor final class Coordinator {
        var lastPage = -1
        let selections = [ReadrNativePageSelection(), ReadrNativePageSelection()]
        private var directionText: String?
        private var rightToLeft = false
        private var transientTask: Task<Void, Never>?
        private var lastTemporaryRange: NSRange?
        private var lastTemporaryNonce = Int.min

        func cancelTransient() { transientTask?.cancel(); transientTask = nil }

        func updateTransient(range: NSRange?, nonce: Int, container: NativePagedContainer,
                             onClear: (() -> Void)?) {
            guard range != lastTemporaryRange || nonce != lastTemporaryNonce else { return }
            cancelTransient()
            lastTemporaryRange = range
            lastTemporaryNonce = nonce
            guard range != nil else { return }
            transientTask = Task { @MainActor [weak container] in
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                guard !Task.isCancelled else { return }
                container?.textView.clearSearchHighlight()
                container?.secondTextView.clearSearchHighlight()
                onClear?()
            }
        }

        /// Page order follows the language of the text as a whole. Paragraph
        /// styles carry their own direction, so the first one (often a foreign
        /// title) must not decide how the pages turn.
        func direction(for text: String) -> Bool {
            if directionText != text {
                directionText = text
                let sample = String(text.prefix(2048))
                if let language = NLLanguageRecognizer.dominantLanguage(for: sample)?.rawValue {
                    rightToLeft = PageAxisResolver.resolve(writingMode: "", direction: "", dir: nil,
                        lang: language, readingDirectionHint: .auto) == .horizontalRTL
                } else {
                    rightToLeft = ReaderParagraphDirection.direction(of: sample) == .rightToLeft
                }
            }
            return rightToLeft
        }
    }
}
#endif
