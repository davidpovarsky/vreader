// Purpose: Adapter that wraps NativeTextPaginator with the PageNavigator protocol.
// Provides page navigation (next/prev/jump), reading position restoration via
// UTF-16 offsets, and text extraction for the current page.
//
// Key decisions:
// - Composes NativeTextPaginator (TextKit 1 layout) + BasePageNavigator (navigation logic).
// - Re-pagination preserves the exact source UTF-16 anchor independently of
//   the visible spread's first page (including an anchor in its second column).
// - currentPageText() and currentPageAttributedText() extract content for the active page.
// - pageContainingOffset() maps a UTF-16 offset to a page index for position restore.
//
// @coordinates-with: NativeTextPaginator.swift, BasePageNavigator.swift,
//   PageNavigator.swift, TXTReaderContainerView.swift, MDReaderContainerView.swift

#if canImport(UIKit)
import UIKit

/// Page navigator backed by NativeTextPaginator (TextKit 1).
/// Conforms to PageNavigator for use with AutoPageTurner and tap zone navigation.
@MainActor
final class NativeTextPageNavigator: PageNavigator {

    // MARK: - Backing Components

    private let paginator = NativeTextPaginator()
    private let base = BasePageNavigator()
    private(set) var currentAnchorUTF16: Int?
    private(set) var visiblePageCount = 1

    // MARK: - PageNavigator Conformance

    var currentPage: Int { base.currentPage }

    var totalPages: Int {
        get { base.totalPages }
        set { base.totalPages = newValue }
    }

    weak var delegate: (any PageNavigatorDelegate)? {
        get { base.delegate }
        set { base.delegate = newValue }
    }

    var progression: Double { base.progression }

    var visiblePageIndices: [Int] {
        ReadrPageSpread.indices(containing: currentPage, total: totalPages, columns: visiblePageCount)
    }

    var isOnLastSpread: Bool { (visiblePageIndices.last ?? 0) >= totalPages - 1 }

    var pageDisplayLabel: String {
        guard let first = visiblePageIndices.first, let last = visiblePageIndices.last else { return "0 / 0" }
        return first == last ? "\(first + 1) / \(totalPages)"
            : "\(first + 1)–\(last + 1) / \(totalPages)"
    }

    var pageAccessibilityLabel: String {
        guard let first = visiblePageIndices.first, let last = visiblePageIndices.last else { return String(localized: "Page 0 of 0") }
        return first == last ? String(localized: "Page \(String(first + 1)) of \(String(totalPages))")
            : String(localized: "Pages \(String(first + 1))–\(String(last + 1)) of \(String(totalPages))")
    }

    func configureSpread(columns: Int) {
        visiblePageCount = columns == 2 ? 2 : 1
    }

    func nextPage() {
        guard let last = visiblePageIndices.last, last + 1 < totalPages else { return }
        jumpToPage(last + 1)
    }

    func previousPage() {
        guard let first = visiblePageIndices.first, first > 0 else { return }
        jumpToPage(max(first - visiblePageCount, 0))
    }

    func jumpToPage(_ page: Int) {
        base.jumpToPage(page)
        currentAnchorUTF16 = currentPageCharRange?.location
    }

    // MARK: - Pagination

    /// Paginate plain text. Preserve the actual source offset.
    func paginate(text: String, font: UIFont, viewportSize: CGSize) {
        let previousAnchor = currentAnchorUTF16
        paginator.paginate(text: text, font: font, viewportSize: viewportSize)
        base.totalPages = paginator.totalPages
        restorePosition(from: previousAnchor)
    }

    /// Paginate attributed text. Preserve the actual source offset.
    func paginateAttributed(attributedText: NSAttributedString, viewportSize: CGSize) {
        let previousAnchor = currentAnchorUTF16
        paginator.paginateAttributed(attributedText: attributedText, viewportSize: viewportSize)
        base.totalPages = paginator.totalPages
        restorePosition(from: previousAnchor)
    }

    // MARK: - Page Content

    /// Returns the plain text for the current page, or nil if no pages.
    func currentPageText(from text: String) -> String? {
        guard currentPage < paginator.pages.count else { return nil }
        let range = paginator.pages[currentPage].charRange
        let nsString = text as NSString
        guard range.location + range.length <= nsString.length else { return nil }
        return nsString.substring(with: range)
    }

    /// Returns the attributed text for the current page, or nil if no pages.
    func currentPageAttributedText(from attributedText: NSAttributedString) -> NSAttributedString? {
        guard currentPage < paginator.pages.count else { return nil }
        let range = paginator.pages[currentPage].charRange
        guard range.location + range.length <= attributedText.length else { return nil }
        return attributedText.attributedSubstring(from: range)
    }

    // MARK: - Position Restoration

    /// Returns the page index containing the given UTF-16 offset, or nil.
    func pageContainingOffset(utf16Offset: Int) -> Int? {
        paginator.pageContaining(offsetUTF16: utf16Offset)
    }

    /// Jump to the page containing the given UTF-16 offset.
    /// No-op if offset is out of range.
    func jumpToOffset(utf16Offset: Int) {
        if let page = pageContainingOffset(utf16Offset: utf16Offset) {
            base.jumpToPage(page)
            currentAnchorUTF16 = utf16Offset
        } else if let last = paginator.pages.last,
                  utf16Offset == NSMaxRange(last.charRange) {
            // EOF is a valid source caret even though it is outside every
            // half-open character range. Keep the exact anchor separately.
            base.jumpToPage(paginator.pages.count - 1)
            currentAnchorUTF16 = utf16Offset
        }
    }

    /// Returns the UTF-16 character range for the current page, or nil.
    var currentPageCharRange: NSRange? {
        charRange(at: currentPage)
    }

    /// Read a second column without mutating navigation/delegate state.
    func charRange(at page: Int) -> NSRange? {
        guard page >= 0, page < paginator.pages.count else { return nil }
        return paginator.pages[page].charRange
    }

    // MARK: - Private

    private func restorePosition(from previousAnchor: Int?) {
        guard let last = paginator.pages.last else {
            currentAnchorUTF16 = nil
            return
        }
        let maximum = NSMaxRange(last.charRange)
        let target = min(max(previousAnchor ?? 0, 0), maximum)
        jumpToOffset(utf16Offset: target)
    }
}
#endif
