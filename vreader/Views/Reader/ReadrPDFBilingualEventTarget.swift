import Foundation

enum ReadrPDFBilingualEventTarget {
    nonisolated static func accepts(_ notification: Notification, readerToken: UUID?, fingerprintKey: String) -> Bool {
        ReadrReaderEventTarget.accepts(notification, readerToken: readerToken)
            && notification.userInfo?["fingerprintKey"] as? String == fingerprintKey
    }

    nonisolated static func userInfo(readerToken: UUID?, fingerprintKey: String) -> [AnyHashable: Any] {
        ReadrReaderEventTarget.userInfo(readerToken: readerToken,
            merging: ["fingerprintKey": fingerprintKey]) ?? ["fingerprintKey": fingerprintKey]
    }
}
