import Foundation

/// Decide which asynchronous result still belongs to the active PDF interaction.
enum ReadrPDFInteractionState {
    enum Turn: Equatable {
        case ignore, local, prepare(Int), activate(Int)
    }

    /// During activation the session may still hold its previous source.
    /// Use the canonical page until activation has actually finished.
    static func turn(activePage: Int?, currentPage: Int, count: Int, forward: Bool, local: Bool) -> Turn {
        let page = activePage ?? currentPage
        guard page >= 0, page < count else { return .ignore }
        if activePage != nil && local { return .local }
        let next = page + (forward ? 1 : -1)
        guard next >= 0, next < count else { return .ignore }
        return activePage == nil ? .activate(next) : .prepare(next)
    }

    struct Resume {
        private(set) var pending = false
        mutating func request(_ resume: Bool) { pending = pending || resume }
        mutating func clear() { pending = false }
    }

    struct Menu {
        var pending: UUID?

        /// Dismissal and completion compete for the same producer token.
        mutating func take(_ token: UUID) -> Bool {
            guard pending == token else { return false }
            pending = nil
            return true
        }
    }

    /// PDFKit can mutate the existing PDFSelection object as a handle moves.
    struct NativeSelection: Equatable {
        let page: Int
        let ranges: [NSRange]
    }

    /// Corrected text belongs to one exact native range. Compare by value:
    /// PDFKit may return a new object for the same range, or move the range
    /// inside the same object.
    static func keepsMapping(captured: NativeSelection?, current: NativeSelection?) -> Bool {
        guard let captured, !captured.ranges.isEmpty else { return false }
        return captured == current
    }

    struct NativeDrag {
        var pending: NativeSelection?
        var hidden = false {
            didSet { if hidden { pending = nil } }
        }

        func canPublish(_ current: NativeSelection?) -> Bool {
            !hidden && pending != nil && pending == current
        }

        /// Defer only notifications for the exact range being prepared.
        func shouldForward(_ current: NativeSelection?) -> Bool {
            !hidden && !canPublish(current)
        }
    }
}
