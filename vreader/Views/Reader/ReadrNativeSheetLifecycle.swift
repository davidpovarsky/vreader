// Serializes native SwiftUI sheets. The outgoing presentation retains its
// identity until onDismiss; only then may the latest queued item mount.
import Foundation

struct ReadrNativeSheetLifecycle<Item: Identifiable> {
    private(set) var item: Item?
    private(set) var active: Item?
    private(set) var isDismissing = false
    private var queued: Item?

    mutating func present(_ request: Item) {
        guard let active else {
            self.active = request
            item = request
            return
        }
        if active.id == request.id {
            guard !isDismissing else { return }
            self.active = request
            item = request
            return
        }
        queued = request
        item = nil
        isDismissing = true
    }

    mutating func dismiss(id: Item.ID) {
        guard active?.id == id else { return }
        item = nil
        isDismissing = true
    }

    mutating func beginInteractiveDismissal() {
        guard let active else { return }
        dismiss(id: active.id)
    }

    mutating func cancelAll() {
        queued = nil
        beginInteractiveDismissal()
    }

    @discardableResult
    mutating func didDismiss() -> Item? {
        guard let outgoing = active else { return nil }
        active = nil
        item = nil
        isDismissing = false
        let next = queued
        queued = nil
        if let next { present(next) }
        return outgoing
    }
}
