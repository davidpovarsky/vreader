import Foundation

/// Reader-originated actions never choose a recipient from a global "current"
/// reader. Nil/nil remains valid for isolated legacy callers; a bound reader
/// requires the exact token captured by its producer.
enum ReadrReaderEventTarget {
    nonisolated static func accepts(_ notification: Notification, readerToken: UUID?) -> Bool {
        (notification.userInfo?["readerToken"] as? UUID) == readerToken
    }

    nonisolated static func acceptsPosition(_ notification: Notification, session: AIDocumentSessionID) -> Bool {
        guard accepts(notification, readerToken: session.readerToken),
              let locator = notification.object as? Locator else { return false }
        return locator.bookFingerprint.canonicalKey == session.fingerprintKey
    }

    nonisolated static func userInfo(readerToken: UUID?, merging values: [AnyHashable: Any]? = nil) -> [AnyHashable: Any]? {
        var result = values ?? [:]
        if let readerToken { result["readerToken"] = readerToken }
        return result.isEmpty ? nil : result
    }
}

enum ReadrReaderPositionBroadcast {
    static func post(_ locator: Locator, readerToken: UUID?, on center: NotificationCenter = .default) {
        center.post(name: .readerPositionDidChange, object: locator,
            userInfo: ReadrReaderEventTarget.userInfo(readerToken: readerToken))
    }
}
