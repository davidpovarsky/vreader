import Foundation

/// User preference, deliberately separate from parser provenance in existing shards.
public enum ArticleExtraction: String, CaseIterable, Identifiable, Sendable {
    case automatic, legibility, readability, sourceRules, feedContent
    public static let storageKey = "asufa.article.extraction"
    public var id: String { rawValue }

    public static func selected(in defaults: UserDefaults = .standard) -> Self {
        if let value = defaults.string(forKey: storageKey).flatMap(Self.init(rawValue:)) { return value }
        // Honour the old controls without rewriting either preference or any article.
        if (defaults.object(forKey: "readerContentByDefault") as? Bool) == false { return .feedContent }
        switch defaults.string(forKey: ReaderParserEngine.storageKey) {
        case ReaderParserEngine.legibility.rawValue: return .legibility
        case ReaderParserEngine.readability.rawValue: return .readability
        default: return .automatic
        }
    }

    var parser: ReaderParserEngine? {
        switch self {
        case .legibility: return .legibility
        case .readability: return .readability
        case .automatic, .sourceRules, .feedContent: return nil
        }
    }
}
