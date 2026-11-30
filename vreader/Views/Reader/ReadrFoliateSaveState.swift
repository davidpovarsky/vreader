// Retains the real source anchor and draft across a failed asynchronous save.
#if canImport(UIKit)
import Foundation

struct ReadrFoliateSaveRequest: Equatable {
    let id = UUID()
    let selection: ReadrFoliateSelection
    let color: NamedHighlightColor
    let note: String?
}

struct ReadrFoliateSaveState {
    private(set) var request: ReadrFoliateSaveRequest?
    private(set) var failed = false

    mutating func begin(_ request: ReadrFoliateSaveRequest) {
        self.request = request
        failed = false
    }

    /// A completed write may remain valid, but stale UI feedback must never
    /// interrupt the next selection or a reader that has already disappeared.
    mutating func finish(id: UUID, succeeded: Bool) -> Bool {
        guard request?.id == id else { return false }
        if succeeded { request = nil }
        failed = !succeeded
        return true
    }

    mutating func cancel() {
        request = nil
        failed = false
    }
}
#endif
