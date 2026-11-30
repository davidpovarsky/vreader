#if canImport(UIKit)
import Foundation

/// Keeps each native PDF page's locator paired with that page's geometry.
/// The returned suffix contains only uncommitted events, so retry cannot
/// duplicate earlier page highlights after a partial persistence failure.
@MainActor
enum ReadrPDFHighlightWriter {
    static func save(
        events: [ReaderSelectionEvent], fingerprint: DocumentFingerprint, totalPages: Int,
        notePage: Int? = nil, note: String? = nil,
        create: @MainActor (Locator, ReaderSelectionEvent, String?) async -> Bool
    ) async -> [ReaderSelectionEvent] {
        for index in events.indices {
            let event = events[index]
            guard case .pdf(let page, let rects) = event.anchor,
                  page >= 0, page < totalPages, !rects.isEmpty,
                  let locator = LocatorFactory.pdf(
                    fingerprint: fingerprint, page: page,
                    totalProgression: Double(page) / Double(max(totalPages - 1, 1)),
                    textQuote: event.selectedText
                  ),
                  await create(locator, event, page == notePage ? note : nil) else {
                return Array(events[index...])
            }
        }
        return []
    }
}
#endif
