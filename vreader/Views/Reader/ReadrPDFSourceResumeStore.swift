#if canImport(UIKit)
import Foundation

/// A subordinate, device-local cache. Canonical PDF locators still persist only
/// their original page/quote contract. No text is stored here or synchronized.
@MainActor
struct ReadrPDFSourceResumeStore {
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private struct Entry: Codable {
        let fingerprint: String
        let page: Int
        let textSHA256: String
        let offsetUTF16: Int
    }

    func save(fingerprint: String, source: ReadrPDFPageSource, offsetUTF16: Int) {
        guard source.pageIndex >= 0, offsetUTF16 >= 0, offsetUTF16 <= source.lengthUTF16 else { return }
        let entry = Entry(fingerprint: fingerprint, page: source.pageIndex,
            textSHA256: source.textSHA256, offsetUTF16: offsetUTF16)
        guard let data = try? JSONEncoder().encode(entry) else { return }
        defaults.set(data, forKey: key(fingerprint))
    }

    func offset(fingerprint: String, canonicalPage: Int, source: ReadrPDFPageSource) -> Int? {
        guard canonicalPage == source.pageIndex,
              let data = defaults.data(forKey: key(fingerprint)),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.fingerprint == fingerprint, entry.page == canonicalPage,
              entry.textSHA256 == source.textSHA256,
              entry.offsetUTF16 >= 0, entry.offsetUTF16 <= source.lengthUTF16 else { return nil }
        return entry.offsetUTF16
    }

    func remove(fingerprint: String) { defaults.removeObject(forKey: key(fingerprint)) }
    private func key(_ fingerprint: String) -> String { "readrPDFSourceResume." + ReadrPDFSourceDigest.sha256(fingerprint) }
}
#endif
