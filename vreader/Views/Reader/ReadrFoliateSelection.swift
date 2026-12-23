// Foliate's CFI remains the authoritative anchor; token-backed actions never
// reinterpret the menu's unlocated text payload as book-global UTF-16 offsets.
#if canImport(UIKit)
import Foundation
import Observation

extension Notification.Name {
    static let foliateSelectionCleared = Notification.Name("vreader.foliateSelectionCleared")
}

struct ReadrFoliateSelection: Equatable, Sendable {
    let fingerprint: DocumentFingerprint
    let cfi: String
    let text: String

    init?(userInfo: [AnyHashable: Any]?, bookKey: String?) {
        guard let bookKey, let userInfo,
              userInfo["fingerprintKey"] as? String == bookKey,
              let fingerprint = DocumentFingerprint(canonicalKey: bookKey),
              let cfi = userInfo["cfi"] as? String,
              !cfi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let text = userInfo["text"] as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.fingerprint = fingerprint
        self.cfi = cfi
        self.text = text
    }

    var anchor: AnnotationAnchor {
        // Existing Foliate persistence encodes CFI with no DOM XPath. Preserve
        // that representation: the Foliate renderer/resolver reads the CFI.
        .epub(href: "", cfi: cfi, serializedRange: EPUBSerializedRange(
            startContainerPath: "", startOffset: 0, endContainerPath: "", endOffset: 0))
    }

    var locator: Locator {
        Locator(bookFingerprint: fingerprint, href: nil, progression: nil, totalProgression: nil,
            cfi: cfi, page: nil, charOffsetUTF16: nil, charRangeStartUTF16: nil,
            charRangeEndUTF16: nil, textQuote: text, textContextBefore: nil, textContextAfter: nil)
    }
}

@MainActor @Observable
final class ReadrFoliateSelectionSession {
    private var cache = ReadiumSelectionTokenCache<ReadrFoliateSelection>()
    private(set) var token: UUID?

    func store(_ selection: ReadrFoliateSelection) -> UUID {
        let token = cache.store(selection)
        self.token = token
        return token
    }

    func consume(token: UUID?) -> ReadrFoliateSelection? {
        guard let selection = cache.resolve(token: token) else { return nil }
        self.token = nil
        return selection
    }

    /// The menu closed after `action`. A colour or a note keeps its passage, because their
    /// observers can run after the menu closes; any other action releases it.
    func didDispatch(_ action: SelectionPopoverAction, token: UUID?) {
        cache.didDispatch(action, token: token)
        if cache.isEmpty { self.token = nil }
    }

    func clear() {
        cache.clear()
        token = nil
    }

    func save(
        _ selection: ReadrFoliateSelection, color: NamedHighlightColor, note: String?,
        persistence: any HighlightPersisting, on center: NotificationCenter = .default
    ) async throws {
        let record = try await persistence.addHighlight(
            locator: selection.locator, anchor: selection.anchor, selectedText: selection.text,
            color: color.rawValue, note: HighlightCoordinator.normalizedNote(note),
            toBookWithKey: selection.fingerprint.canonicalKey)
        // Paint only after persistence succeeds, with the stored color.
        center.post(name: .foliateRequestAnnotationJSCreate, object: nil,
            userInfo: ["cfi": selection.cfi, "color": record.color,
                "fingerprintKey": selection.fingerprint.canonicalKey])
    }
}
#endif
