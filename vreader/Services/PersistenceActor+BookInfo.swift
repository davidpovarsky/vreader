// Purpose: Saves the title and author a reader edits on the book info page.
// Only existing fields are written. The book's identity is its content fingerprint, so its
// positions, notes, cover and backups stay attached to it.
//
// @coordinates-with: BookInfoSheet.swift, LibraryView+Shelf.swift, Book.swift

import Foundation
import SwiftData

extension PersistenceActor {
    /// An empty title is refused; an empty author clears it.
    func updateBookInfo(fingerprintKey key: String, title: String, author: String) async throws {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(255))
        let author = author.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw PersistenceError.invalidContent("Empty title") }
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<Book>(predicate: #Predicate<Book> { $0.fingerprintKey == key })
        descriptor.fetchLimit = 1
        guard let book = try context.fetch(descriptor).first else { throw ImportError.bookNotFound(key) }
        book.title = title
        book.author = author.isEmpty ? nil : author
        try context.save()
    }
}
