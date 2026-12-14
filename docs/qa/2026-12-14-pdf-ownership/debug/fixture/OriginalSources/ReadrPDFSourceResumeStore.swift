#if canImport(UIKit)
import Foundation

/// Device-local presentation values, independent of a live PDFKit object.
/// Page identity still comes from the unchanged canonical PDF locator.
struct ReadrPDFPresentationResume: Codable, Equatable, Sendable {
    let pageIndex: Int
    let pageCount: Int
    let pointX: Double
    let pointY: Double
    let scaleFactor: Double
    let autoScales: Bool
    let displayBox: Int

    var isValid: Bool {
        pageIndex >= 0 && pageCount > pageIndex && displayBox >= 0
            && pointX.isFinite && pointY.isFinite
            && scaleFactor.isFinite && scaleFactor > 0
    }
}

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

    /// Separate from the text record: scanned PDFs have no text digest/offset,
    /// and saving Original Pages must not erase Reading View's resume record.
    private struct NativeEntry: Codable {
        let fingerprint: String
        let presentation: ReadrPDFPresentationResume
    }

    func saveNativePresentation(_ presentation: ReadrPDFPresentationResume,
                                fingerprint: String) {
        guard !fingerprint.isEmpty, presentation.isValid,
              let data = try? JSONEncoder().encode(NativeEntry(
                fingerprint: fingerprint, presentation: presentation)) else { return }
        defaults.set(data, forKey: nativeKey(fingerprint))
    }

    func nativePresentation(fingerprint: String, canonicalPage: Int) -> ReadrPDFPresentationResume? {
        guard !fingerprint.isEmpty, canonicalPage >= 0,
              let data = defaults.data(forKey: nativeKey(fingerprint)),
              let entry = try? JSONDecoder().decode(NativeEntry.self, from: data),
              entry.fingerprint == fingerprint, entry.presentation.isValid,
              entry.presentation.pageIndex == canonicalPage else { return nil }
        return entry.presentation
    }

    private func nativeKey(_ fingerprint: String) -> String {
        "readrPDFNativePresentation." + ReadrPDFSourceDigest.sha256(fingerprint)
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
