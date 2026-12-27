#if canImport(UIKit)
import Foundation
import Observation
import PDFKit
import UIKit

/// Presentation state for the existing PDF book/session. Only a bounded window
/// of original page text is cached; page numbers remain canonical PDF positions.
@MainActor
@Observable
final class ReadrPDFReadingSession {
    private(set) var source: ReadrPDFPageSource?
    private(set) var offsetUTF16 = 0
    private(set) var scrollTarget: Int?
    private(set) var navigationNonce = 0
    private(set) var searchRange: NSRange?
    private(set) var status: String?
    private(set) var isActive = false
    private(set) var navigator = NativeTextPageNavigator()
    private(set) var pagedCurrentPage = 0
    private(set) var hasPagination = false
    @ObservationIgnored private weak var connection: ReadrPDFViewConnection?
    @ObservationIgnored private var pageCache: [Int: ReadrPDFPageSource] = [:]
    @ObservationIgnored private var clearSearchTask: Task<Void, Never>?
    private let resumeStore: ReadrPDFSourceResumeStore
    private var fingerprint = ""
    private var originalViewport: ReadrPDFNativeViewport?
    private var initialSourceID: String?
    private var initialOffset = 0
    private var canRestoreOriginalViewport = false
    private var hasNavigatedSinceEntry = false
    private var returnDestination: ReadrPDFDestinationTarget?
    private var returnDestinationOffset = 0

    init(resumeStore: ReadrPDFSourceResumeStore = ReadrPDFSourceResumeStore()) {
        self.resumeStore = resumeStore
    }

    var totalPDFPages: Int { connection?.pdfView?.document?.pageCount ?? 0 }

    @discardableResult
    func activate(connection: ReadrPDFViewConnection, fingerprint: String,
                  pageIndex: Int, allowResume: Bool) -> Bool {
        guard connection.capabilities.canReadText else { invalidate(); return false }
        if isActive, self.connection === connection,
           source?.documentIdentity == connection.documentIdentity {
            return source?.pageIndex == pageIndex || moveToPage(pageIndex, offsetUTF16: 0)
        }
        invalidate()
        self.connection = connection
        self.fingerprint = fingerprint
        originalViewport = ReadrPDFNativeViewport.capture(connection: connection)
        if let view = connection.pdfView, let nativePage = view.currentPage, let document = view.document {
            canRestoreOriginalViewport = originalViewport?.pageIndex == pageIndex
                && document.index(for: nativePage) == pageIndex
        }
        guard moveToPage(pageIndex, offsetUTF16: 0), let source else { return false }
        let resumed = allowResume ? resumeStore.offset(fingerprint: fingerprint,
            canonicalPage: pageIndex, source: source) : nil
        let nativeOffset = originalViewport.flatMap { viewport -> Int? in
            guard viewport.pageIndex == pageIndex, let point = viewport.point else { return nil }
            return source.offset(at: point, connection: connection)
        }
        offsetUTF16 = resumed ?? nativeOffset ?? 0
        scrollTarget = offsetUTF16
        initialSourceID = source.id
        initialOffset = offsetUTF16
        hasNavigatedSinceEntry = false
        status = resumed != nil || nativeOffset != nil ? nil
            : String(localized: "Reading view starts at this PDF page. An exact text position is unavailable.")
        isActive = true
        return true
    }

    @discardableResult
    func moveToPage(_ pageIndex: Int, offsetUTF16: Int) -> Bool {
        guard let connection, connection.capabilities.canReadText,
              let next = pageSource(pageIndex, connection: connection),
              offsetUTF16 >= 0, offsetUTF16 <= next.lengthUTF16 else { return false }
        let changed = source?.id != next.id
        if isActive { hasNavigatedSinceEntry = true }
        returnDestination = nil
        source = next
        self.offsetUTF16 = offsetUTF16
        scrollTarget = offsetUTF16
        navigationNonce &+= 1
        clearTemporaryHighlight()
        status = nil
        if changed {
            navigator = NativeTextPageNavigator()
            pagedCurrentPage = 0
            hasPagination = false
        } else if hasPagination {
            navigator.jumpToOffset(utf16Offset: offsetUTF16)
            pagedCurrentPage = navigator.currentPage
        }
        return true
    }

    func updateOffset(_ offset: Int, sourceID: String) {
        guard isActive, let source, source.id == sourceID,
              offset >= 0, offset <= source.lengthUTF16, offset != offsetUTF16 else { return }
        offsetUTF16 = offset
        flushResume()
    }

    func repaginate(attributedText: NSAttributedString, viewportSize: CGSize,
                    columns: Int, sourceID: String) {
        guard isActive, let source, source.id == sourceID,
              attributedText.string.utf16.elementsEqual(source.text.utf16),
              viewportSize.width.isFinite, viewportSize.height.isFinite,
              viewportSize.width > 0, viewportSize.height > 0 else { return }
        let anchor = offsetUTF16
        navigator.configureSpread(columns: columns)
        navigator.paginateAttributed(attributedText: attributedText, viewportSize: viewportSize)
        navigator.jumpToOffset(utf16Offset: anchor)
        pagedCurrentPage = navigator.currentPage
        hasPagination = true
    }

    @discardableResult
    func turn(forward: Bool, layout: EPUBLayoutPreference) -> Bool {
        guard isActive, let source, let connection else { return false }
        if layout == .paged, hasPagination, navigator.totalPages > 0,
           forward ? !navigator.isOnLastSpread : (navigator.visiblePageIndices.first ?? 0) > 0 {
            if forward { navigator.nextPage() } else { navigator.previousPage() }
            pagedCurrentPage = navigator.currentPage
            updateOffset(navigator.currentAnchorUTF16 ?? 0, sourceID: source.id)
            clearTemporaryHighlight()
            return true
        }
        let nextIndex = source.pageIndex + (forward ? 1 : -1)
        guard let next = pageSource(nextIndex, connection: connection) else { return false }
        let moved = moveToPage(nextIndex, offsetUTF16: forward ? 0 : next.lengthUTF16)
        if moved { flushResume() }
        return moved
    }

    @discardableResult
    func navigate(to target: ReadrPDFTextTarget) -> Bool {
        guard isActive, let connection,
              ReadrPDFNavigationResolver.selection(for: target, in: connection) != nil,
              moveToPage(target.pageIndex, offsetUTF16: target.range.startUTF16),
              let source, let range = target.validatedRange(in: source.text) else { return false }
        searchRange = range
        let nonce = navigationNonce
        clearSearchTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard let self, self.navigationNonce == nonce else { return }
            self.searchRange = nil
        }
        flushResume()
        return true
    }

    @discardableResult
    func navigate(to target: ReadrPDFDestinationTarget) -> Bool {
        guard isActive, let connection,
              ReadrPDFNavigationResolver.destination(for: target, in: connection) != nil,
              let targetSource = pageSource(target.pageIndex, connection: connection) else { return false }
        let exactOffset = targetSource.offset(at: target.point, connection: connection)
        guard moveToPage(target.pageIndex, offsetUTF16: exactOffset ?? 0) else { return false }
        returnDestination = target
        returnDestinationOffset = offsetUTF16
        status = exactOffset == nil ? String(localized: "Opened this PDF page. The outline destination has no exact text position in Reading view.") : nil
        flushResume()
        return true
    }

    func setStatus(_ message: String?) { status = message }
    func clearTemporaryHighlight() {
        clearSearchTask?.cancel()
        clearSearchTask = nil
        searchRange = nil
    }

    func flushResume() {
        guard isActive, let source else { return }
        resumeStore.save(fingerprint: fingerprint, source: source, offsetUTF16: offsetUTF16)
    }

    /// Switching modes keeps the native view/document and its original zoom.
    /// If the source anchor moved, derive a destination from verified glyphs.
    func deactivate() {
        flushResume()
        guard let connection, let source, let view = connection.pdfView,
              let originalPage = source.originalPage(in: connection) else { invalidate(); return }
        // Clear only this session's Reading View position notices. Permission,
        // translation and unresolved-quote notices have their own owners.
        // Native return branches may still report a fresh Original Pages fallback.
        if status == String(localized: "Reading view starts at this PDF page. An exact text position is unavailable.")
            || status == String(localized: "Opened this PDF page. The outline destination has no exact text position in Reading view.") {
            status = nil
        }
        if let target = returnDestination, target.pageIndex == source.pageIndex,
           offsetUTF16 == returnDestinationOffset,
           let native = ReadrPDFNavigationResolver.destination(for: target, in: connection) {
            if target.zoom == 0 { native.zoom = originalViewport?.scaleFactor ?? view.scaleFactor }
            if target.zoom > 0 { view.autoScales = false }
            if view.scaleFactor != native.zoom { view.scaleFactor = native.zoom }
            ReadrPDFNavigationResolver.show(native, in: view)
        } else if canRestoreOriginalViewport, !hasNavigatedSinceEntry,
                  source.id == initialSourceID, offsetUTF16 == initialOffset {
            _ = originalViewport?.restore(connection: connection)
        } else {
            let scale = originalViewport?.scaleFactor ?? view.scaleFactor
            let autoScales = originalViewport?.autoScales ?? view.autoScales
            view.autoScales = false
            view.scaleFactor = scale
            view.autoScales = autoScales
            view.layoutIfNeeded()
            if let glyph = source.glyphBounds(offsetUTF16: offsetUTF16, connection: connection) {
                ReadrPDFNativeNavigation.reveal(glyph, on: originalPage, in: view)
            } else {
                view.openPage(originalPage)
                status = String(localized: "Showing the original PDF page. An exact text position is unavailable.")
            }
        }
        view.layoutIfNeeded()
        // A native point near a page boundary can make the next page current
        // in a continuous view. Keep the reading session's source page.
        if view.currentPage !== originalPage {
            view.openPage(originalPage)
            view.layoutIfNeeded()
            status = String(localized: "Showing the original PDF page. An exact text position is unavailable.")
        }
        isActive = false
        clearTemporaryHighlight()
    }

    func invalidate() {
        flushResume()
        isActive = false
        source = nil
        pageCache = [:]
        connection = nil
        originalViewport = nil
        initialSourceID = nil
        canRestoreOriginalViewport = false
        returnDestination = nil
        clearTemporaryHighlight()
        hasPagination = false
        navigator = NativeTextPageNavigator()
        pagedCurrentPage = 0
    }

    private func pageSource(_ index: Int, connection: ReadrPDFViewConnection) -> ReadrPDFPageSource? {
        guard connection.capabilities.canReadText, index >= 0, index < totalPDFPages else { return nil }
        if let cached = pageCache[index], cached.livePage(in: connection) != nil { return cached }
        guard let captured = ReadrPDFPageSource.capture(pageIndex: index, connection: connection) else { return nil }
        pageCache[index] = captured
        // The active source owns its prepared geometry through projection.
        // Do not let large nearby pages defeat the document cache budget.
        while pageCache.count > 3 || pageCache.values.reduce(0, { $0 + $1.estimatedBytes }) > 12 * 1024 * 1024 {
            guard let farthest = pageCache.keys.max(by: { abs($0 - index) < abs($1 - index) }) else { break }
            pageCache.removeValue(forKey: farthest)
        }
        return captured
    }
}
#endif
