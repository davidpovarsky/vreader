// Purpose: The text of an online book that can be read without the network: the chapter an open
// reader shows, and the chapters stored on this device. Read-only, for listening, sharing and the
// assistant.
//
// Key decisions:
// - An online book has no text of the whole: only these chapters, each at its place in the book
//   (`startUTF16`), the offsets its notes and positions use.
// - The open reader offers its chapter through a closure, so nothing is copied while no one asks.
//
// @coordinates-with: OnlineBookStore.swift, TXTReaderContainerView+Online.swift,
//   ReadrNarrationSourceBuilder.swift, ShareSheet.swift

import Foundation

/// A chapter of an online book, as it is shown.
struct OnlineBookChapterText: Sendable, Equatable {
    let title: String
    /// The chapter's address: its identity.
    let url: String
    /// Where the chapter starts among the book's offsets.
    let startUTF16: Int
    let text: String
}

enum OnlineBookText {
    /// The chapter the reader with this token shows, and how far into it the reader is; nil when
    /// that reader is not reading an online book, or is closed.
    @MainActor
    static func currentChapter(readerToken: UUID) -> (chapter: OnlineBookChapterText, localOffsetUTF16: Int)? {
        OnlineNarrationChapters.chapter(for: readerToken).map {
            (OnlineBookChapterText(title: $0.title, url: $0.url, startUTF16: $0.startUTF16, text: $0.text),
             $0.localOffsetUTF16)
        }
    }

    /// The chapters stored on this device, in the book's order; nil when the file is not an
    /// online book's. Never asks the network.
    static func storedChapters(fileURL: URL, store: OnlineBookStore = .shared) async -> [OnlineBookChapterText]? {
        guard let book = OnlineBookIdentity(fileURL: fileURL) else { return nil }
        return await store.storedChapters(of: book).map {
            OnlineBookChapterText(title: $0.chapter.name, url: $0.chapter.url,
                                  startUTF16: $0.chapter.startUTF16, text: $0.text)
        }
    }

    /// The stored chapters as one text file to share, named after the book; nil when none is
    /// stored yet.
    static func exportFile(fileURL: URL, title: String, store: OnlineBookStore = .shared) async throws -> URL? {
        guard let chapters = await storedChapters(fileURL: fileURL, store: store), !chapters.isEmpty else { return nil }
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters))
            .joined().trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("vreader-share-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(String((name.isEmpty ? "Book" : name).prefix(120))).appendingPathExtension("txt")
        let text = ([title] + chapters.map(\.text)).joined(separator: "\n\n")
        try Data(text.utf8).write(to: file, options: .atomic)
        return file
    }
}

/// The chapter an online book's reader shows, by reader.
@MainActor
enum OnlineNarrationChapters {
    struct Chapter: Equatable {
        let text: String
        let title: String
        var url = ""
        let startUTF16: Int
        let localOffsetUTF16: Int
    }

    private static var readers: [UUID: @MainActor () -> Chapter?] = [:]

    static func register(_ reader: UUID, chapter: @escaping @MainActor () -> Chapter?) { readers[reader] = chapter }
    static func remove(_ reader: UUID) { readers[reader] = nil }
    static func chapter(for reader: UUID) -> Chapter? { readers[reader]?() }
}
