import Foundation

enum ReadrPDFReadingMode: String, CaseIterable, Sendable {
    case originalPages
    case readingView

    var title: String {
        switch self {
        case .originalPages: String(localized: "Original pages")
        case .readingView: String(localized: "Reading view")
        }
    }
}

/// PDF permissions are separate from AI consent, network access and provider
/// authorization. Accessibility-only extraction cannot enable export actions.
struct ReadrPDFCapabilities: Sendable, Equatable {
    let isAvailable: Bool
    let isLocked: Bool
    let allowsCopying: Bool
    let allowsContentAccessibility: Bool
    let allowsCommenting: Bool

    var canReadText: Bool { isAvailable && !isLocked && (allowsCopying || allowsContentAccessibility) }
    var canSelectText: Bool { isAvailable && !isLocked && allowsCopying }
    var canSearchText: Bool { canSelectText }
    var canCreateAnnotations: Bool { canSelectText && allowsCommenting }

    var aiTextExtractionUnavailableReason: String? {
        if !isAvailable { return String(localized: "Open this PDF to use AI text tools.") }
        if isLocked { return String(localized: "Unlock this PDF to use AI text tools.") }
        if !allowsCopying { return String(localized: "This PDF does not allow text extraction for AI.") }
        return nil
    }

    static let unavailable = Self(isAvailable: false, isLocked: false,
        allowsCopying: false, allowsContentAccessibility: false, allowsCommenting: false)
}
