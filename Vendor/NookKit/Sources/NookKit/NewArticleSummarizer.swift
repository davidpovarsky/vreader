import Foundation

/// Builds the body text for a "new articles" notification: one article shows its
/// title, several show the first few titles. The refresh runs in the background,
/// where no article text goes to a model.
public enum NewArticleSummarizer {
    public static func notificationBody(titles: [String], count: Int) async -> String {
        let titles = titles.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return titles.prefix(count <= 1 ? 1 : 3).joined(separator: "\n")
    }
}
