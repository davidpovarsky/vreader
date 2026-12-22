import NookKit
import SwiftUI

public typealias ArticleExtraction = NookKit.ArticleExtraction

public enum ArticleInterface: String, CaseIterable, Identifiable, Sendable {
    case yuedu, nook, netNewsWire
    public static let storageKey = "asufa.article.interface"
    /// Host: hidden until the original NetNewsWire view controllers are mounted
    /// (docs/third-party/NetNewsWire-original-assessment.md). Set to true to offer it again.
    /// The case and its stored raw value stay, so a device that chose it gets it back.
    static let offersNetNewsWire = false
    /// What a picker may list.
    public static var available: [ArticleInterface] {
        allCases.filter { $0 != .netNewsWire || offersNetNewsWire }
    }
    /// What to open for a stored choice. Never written back over the choice.
    public var presented: ArticleInterface {
        Self.available.contains(self) ? self : .yuedu
    }
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .yuedu: "Yuedu"
        case .nook: "Nook"
        case .netNewsWire: "NetNewsWire"
        }
    }
}

/// Installed by the app: what to show when article translation needs the assistant set up
/// (agreement to AI, or a model). The package has no model or settings of its own.
@MainActor
public enum ArticleModelSetup {
    public static var view: (@MainActor () -> AnyView)?
}

/// Installed by the app so the package never owns a second source database.
@MainActor
public enum ArticleSourceRuleRegistration {
    public static var settings: (@MainActor (ReaderStore) -> AnyView)?
}
