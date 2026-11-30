import Foundation
@testable import vreader

enum ReadrTXTLayoutFixture {
    static let texts = [
        "Chapter One\n" + String(repeating: "First source paragraph.\n", count: 20),
        "Chapter Two\nשָׁלוֹם 👩🏽‍💻 cafe\u{301}\n" + String(repeating: "Second source paragraph.\n", count: 30),
        "Chapter Three\n" + String(repeating: "Last source paragraph.\n", count: 20)
    ]
    static let fingerprint = DocumentFingerprint(
        contentSHA256: String(repeating: "b", count: 64), fileByteCount: 5000, format: .txt)

    static func openResult() -> TXTChapterOpenResult {
        let full = texts.joined()
        let data = Data(full.utf8)
        var utf16 = 0
        var bytes: Int64 = 0
        let chapters = texts.enumerated().map { index, text in
            defer { utf16 += text.utf16.count; bytes += Int64(text.utf8.count) }
            return TXTChapter(index: index, title: "Chapter \(index + 1)",
                startByte: bytes, endByte: bytes + Int64(text.utf8.count),
                globalStartUTF16: utf16, textLengthUTF16: text.utf16.count)
        }
        return TXTChapterOpenResult(
            chapterIndex: TXTChapterIndex(chapters: chapters, totalBytes: Int64(data.count),
                detectedEncoding: "UTF-8", totalTextLengthUTF16: full.utf16.count),
            contentLoader: TXTChapterContentLoader(fileData: data, encoding: .utf8),
            fileByteCount: Int64(data.count), detectedEncoding: "UTF-8")
    }

    @MainActor
    static func viewModel() async -> (TXTReaderViewModel, MockTXTService) {
        let service = MockTXTService()
        await service.setChapterOpenResult(openResult())
        let tracker = ReadingSessionTracker(clock: MockClock(), store: MockSessionStore(), deviceId: "fixture")
        return (TXTReaderViewModel(bookFingerprint: fingerprint, txtService: service,
            positionStore: MockPositionStore(), sessionTracker: tracker,
            deviceId: "fixture", positionSaveDebounceNs: 0), service)
    }
}
