// Purpose: Opens a chapter of a book source in the app's own reader.
//
// Key decisions:
// - The reader opens files, so a chapter becomes one: plain text, never the site's markup.
//   Nothing the site sends can run, load or link anywhere.
// - The file is made only of the chapter's name and text. The same chapter gives the same bytes,
//   so the library recognises it, and a saved chapter keeps its place, notes and search.
// - It opens like any catalog book: transient, unless saved from the reader.
// - One chapter is one document. Reading on into the next needs a reader that loads chapters.
//
// @coordinates-with: OnlineBookView.swift, CatalogActionModel.swift, BookSourcePipeline.swift

import Foundation

enum BookSourceChapterFile {
    static func download(
        _ chapter: ChapterInfo, from source: BookSourceSnapshot, pipeline: BookSourcePipeline = .live()
    ) async throws -> URL {
        let text = try await pipeline.chapterContent(source: source, chapterUrl: chapter.url)
        let document = document(title: chapter.name, text: text)
        guard let document else { throw PipelineError.emptyContent }
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("vreader-chapter-\(UUID().uuidString)")
            .appendingPathExtension("txt")
        try Data(document.utf8).write(to: file, options: .atomic)
        return file
    }

    /// The chapter's name, then its paragraphs; nil when the text is blank.
    static func document(title: String, text: String) -> String? {
        let paragraphs = lines(of: text)
        guard !paragraphs.isEmpty else { return nil }
        let heading = lines(of: title).joined(separator: " ")
        // Many sites repeat the chapter's name as its first line.
        let body = paragraphs.first == heading ? Array(paragraphs.dropFirst()) : paragraphs
        return ([heading] + body).filter { !$0.isEmpty }.joined(separator: "\n\n") + "\n"
    }

    private static func lines(of text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let scalars = line.unicodeScalars.filter { $0 == "\t" || $0.properties.generalCategory != .control }
            let plain = String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespaces)
            return plain.isEmpty ? nil : plain
        }
    }
}

extension BookSourcePipeline {
    /// Over the network, as every book source page asks.
    static func live() -> BookSourcePipeline {
        let client = BookSourceHTTPClient()
        return BookSourcePipeline(fetchHTML: { url, headers in try await client.fetchPage(url: url, headers: headers) })
    }
}

extension BookSourceSnapshot {
    /// An address a page of the source gave, which may be relative; nil unless it is a web one.
    func address(_ text: String) -> URL? {
        guard let url = URL(string: text, relativeTo: URL(string: sourceURL))?.absoluteURL, url.isWebAddress else { return nil }
        return url
    }
}

/// What went wrong with a source, in words.
enum BookSourceErrorText {
    static func text(for error: Error) -> String {
        switch error {
        case let error as PipelineError: text(for: error)
        case HTTPClientError.httpError(let status): sourcesText("The site answered with an error (\(status)).")
        case HTTPClientError.networkError(let detail): detail
        case HTTPClientError.decodingFailed: sourcesText("The site’s text could not be read.")
        default: error.localizedDescription
        }
    }

    static func text(for error: PipelineError) -> String {
        switch error {
        case .missingSearchRule, .missingSearchURL: sourcesText("This source has no search rules.")
        case .missingBookInfoRule: sourcesText("This source has no rules for a book’s details.")
        case .missingTocRule: sourcesText("This source has no rules for the contents.")
        case .missingContentRule: sourcesText("This source has no rules for a chapter’s text.")
        case .invalidURL: sourcesText("The source gave an address that can’t be opened.")
        case .emptyContent: sourcesText("The chapter’s page has no text.")
        case .cancelled: sourcesText("Cancelled")
        case .fetchFailed(let detail): detail
        }
    }
}
