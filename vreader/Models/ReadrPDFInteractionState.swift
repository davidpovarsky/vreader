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

    /// PDFKit may adjust a range it is given. Corrected text may be attached
    /// only when the returned range holds the same characters, apart from
    /// whitespace and line ends.
    static func sameText(_ requested: NativeSelection?, _ returned: NativeSelection?, in text: String) -> Bool {
        guard let requested, let returned, requested.page == returned.page else { return false }
        let text = text as NSString
        func characters(_ selection: NativeSelection) -> IndexSet {
            var result = IndexSet()
            for range in selection.ranges where range.location >= 0 && NSMaxRange(range) <= text.length {
                result.insert(integersIn: range.location..<NSMaxRange(range))
            }
            return result.filteredIndexSet {
                UnicodeScalar(text.character(at: $0)).map { !CharacterSet.whitespacesAndNewlines.contains($0) } ?? true
            }
        }
        let wanted = characters(requested)
        return !wanted.isEmpty && wanted == characters(returned)
    }

    struct NativeDrag {
        enum Change: Equatable {
            case wait, correct, forward, end
        }

        /// PDFKit keeps moving the range after the finger lifts, and may
        /// report the first change only then.
        static let settling: TimeInterval = 5
        /// Keeps a range PDFKit will not accept from restarting forever.
        static let maximumCorrections = 3
        /// A shorter touch that changed nothing is a swipe, not a selection.
        static let minimumHold: TimeInterval = 0.3

        var pending: NativeSelection?
        private var released: TimeInterval?
        private var published: NativeSelection?
        private var corrections = 0
        var hidden = false {
            didSet { if hidden { finish() } }
        }

        /// Times are system uptime, so a clock change cannot stretch the wait.
        /// Returns whether the touch can still turn into a selection.
        mutating func release(at time: TimeInterval, began: TimeInterval, changed: Bool) -> Bool {
            finish()
            guard !hidden, changed || time - began >= Self.minimumHold else { return false }
            released = time
            return true
        }

        /// The drag stays open: PDFKit may move the range again after this.
        mutating func publish(_ range: NativeSelection?) {
            pending = nil
            published = range
            corrections += 1
        }

        mutating func finish() {
            pending = nil
            released = nil
            published = nil
            corrections = 0
        }

        /// A new range that follows a finished drag still belongs to that
        /// drag, so it needs the same correction instead of being shown as is.
        /// Clearing the selection ends the drag: a later range is a new choice.
        func change(to current: NativeSelection?, at time: TimeInterval) -> Change {
            guard shouldForward(current) else { return .wait }
            if current == nil { return .end }
            guard let released, let current, !current.ranges.isEmpty, current != published,
                  corrections < Self.maximumCorrections,
                  (0...Self.settling).contains(time - released) else { return .forward }
            return .correct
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
