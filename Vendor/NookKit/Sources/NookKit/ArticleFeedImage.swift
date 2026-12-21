import Foundation

/// Host addition: the first picture the feed itself supplied, for list rows. Reads only the
/// article already in memory; loading the picture is up to the row that shows it.
@MainActor
private enum ArticleFeedImageCache {
    final class Entry {
        let url: URL?
        init(_ url: URL?) { self.url = url }
    }
    static let entries: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 2000
        return cache
    }()
}

extension Article {
    @MainActor public var feedImageURL: URL? {
        guard let contentHTML, !contentHTML.isEmpty else { return nil }
        let key = "\(id)|\(contentHTML.utf8.count)" as NSString
        if let entry = ArticleFeedImageCache.entries.object(forKey: key) { return entry.url }
        var found = ArticlePreviewHTML.images(in: contentHTML, baseURL: url).first
        // As upstream's `upgradedToHTTPS()`: rows load no pictures over plain http.
        if let http = found, http.scheme?.lowercased() == "http" {
            var parts = URLComponents(url: http, resolvingAgainstBaseURL: true)
            parts?.scheme = "https"
            found = parts?.url
        }
        ArticleFeedImageCache.entries.setObject(.init(found), forKey: key)
        return found
    }
}
