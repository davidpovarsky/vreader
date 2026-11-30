// Stable selection-action presentation contract for the Readr annotation bar.
// The original four actions remain available; Copy is primary and Define is
// restored through native overflow. Identifiers survive the structural change.
import Foundation

enum SelectionPopoverActionRow: String, CaseIterable, Equatable {
    case note
    case askAI
    case read
    case copy
    case translate
    case define

    static let primaryActions: [Self] = [.note, .askAI, .read, .copy]
    static let overflowActions: [Self] = [.translate, .define]

    var dispatchAction: SelectionPopoverAction {
        switch self {
        case .note: .note
        case .translate: .translate
        case .askAI: .askAI
        case .read: .read
        case .copy: .copy
        case .define: .define
        }
    }

    var label: String {
        switch self {
        case .note: "Note"
        case .translate: "Translate"
        case .askAI: "Ask"
        case .read: "Listen"
        case .copy: "Copy"
        case .define: "Define"
        }
    }

    var systemImage: String {
        switch self {
        case .note: "note.text"
        case .translate: "character.book.closed"
        case .askAI: "sparkles"
        case .read: "headphones"
        case .copy: "doc.on.doc"
        case .define: "text.book.closed"
        }
    }

    var isAccent: Bool { self == .askAI }

    var accessibilityIdentifier: String {
        switch self {
        case .note: "selectionPopoverNote"
        case .translate: "selectionPopoverTranslate"
        case .askAI: "selectionPopoverAskAI"
        case .read: "selectionPopoverRead"
        case .copy: "selectionPopoverCopy"
        case .define: "selectionPopoverDefine"
        }
    }
}
