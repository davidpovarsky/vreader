import Foundation

/// A mount-time source offset, independent of the book's initial restoration.
/// Freezing the active layout lets the host capture the current source position
/// before SwiftUI replaces its reader surface. It avoids observing live scroll
/// offsets in body, which previously caused a restore feedback loop.
struct ReadrTextLayoutHandoff {
    private(set) var activeLayout: EPUBLayoutPreference?
    private(set) var restoreOffset: Int?
    private(set) var revision = 0
    private(set) var selectionRevision = 0

    mutating func initialize(layout: EPUBLayoutPreference) {
        if activeLayout == nil { activeLayout = layout }
    }

    mutating func commit(layout: EPUBLayoutPreference, sourceOffset: Int) {
        restoreOffset = sourceOffset
        activeLayout = layout
        revision &+= 1
        invalidateSelection()
    }

    mutating func invalidateSelection() { selectionRevision &+= 1 }
}
