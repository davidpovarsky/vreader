import NookKit
import SwiftUI

public typealias ArticleExtraction = NookKit.ArticleExtraction

public enum ArticleInterface: String, CaseIterable, Identifiable, Sendable {
    case yuedu, nook, netNewsWire
    public static let storageKey = "asufa.article.interface"
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .yuedu: "Yuedu"
        case .nook: "Nook"
        case .netNewsWire: "NetNewsWire"
        }
    }
}

/// Installed by the app so the package never owns a second source database.
@MainActor
public enum ArticleSourceRuleRegistration {
    public static var settings: (@MainActor (ReaderStore) -> AnyView)?
}
