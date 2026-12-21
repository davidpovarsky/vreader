// Purpose: What makes a book on a source's site the same book everywhere: the source and the
// book's address.
//
// Key decisions:
// - A library book is identified by the bytes of its file. So an online book has a file, a small
//   document that names its source and address and nothing else. The same book always gives the
//   same bytes, and with them the same fingerprint.
// - Importing, deduplication, notes, reading positions, backup and restore therefore treat an
//   online book as any text file. No schema and no stored field is added for it.
// - The document's format must never change: another byte is another book.
//
// @coordinates-with: OnlineBookStore.swift, OnlineBookTXTService.swift, OnlineBookView.swift

import CryptoKit
import Foundation

struct OnlineBookIdentity: Codable, Hashable, Sendable {
    /// The source's `sourceURL`, its identity in the app.
    let source: String
    /// The book's own absolute address.
    let book: String

    private static let header = "ASUFA-ONLINE-BOOK/1"
    private static let maximumBytes = 16 * 1024

    /// Nil unless `address`, which may be relative, names a web page.
    init?(source: BookSourceSnapshot, address: String) {
        guard let url = source.address(address),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return nil }
        parts.fragment = nil
        guard let book = parts.string, source.sourceURL.utf8.count + book.utf8.count < Self.maximumBytes / 4 else { return nil }
        self.source = source.sourceURL
        self.book = book
    }

    /// The identity a library file holds; nil for every ordinary text.
    init?(fileURL: URL) {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: Self.maximumBytes + 1), data.count <= Self.maximumBytes else { return nil }
        self.init(document: data)
    }

    init?(document: Data) {
        let start = Data((Self.header + "\n").utf8)
        guard document.starts(with: start),
              let identity = try? JSONDecoder().decode(Self.self, from: document.dropFirst(start.count)),
              // Only a document this app would write: anything else is somebody's text.
              identity.document == document,
              let url = URL(string: identity.book), url.isWebAddress else { return nil }
        self = identity
    }

    var document: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Two strings always encode.
        let json = (try? encoder.encode(self)) ?? Data()
        return Data((Self.header + "\n").utf8) + json + Data("\n".utf8)
    }

    var fingerprint: DocumentFingerprint {
        let data = document
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return DocumentFingerprint(contentSHA256: hash, fileByteCount: Int64(data.count), format: .txt)
    }

    /// A temporary file for the importer.
    func writeDocument() throws -> URL {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("vreader-online-\(UUID().uuidString)")
            .appendingPathExtension("txt")
        try document.write(to: file, options: .atomic)
        return file
    }
}
