// Purpose: Tests for LibraryViewModel.importFiles() — the import wiring.
// Covers happy path, multiple URLs, error handling, partial failure, and empty input.

import Testing
import Foundation
import SwiftData
@testable import vreader

@Suite("LibraryViewModel.importFiles")
struct LibraryViewModelImportTests {

    @Test @MainActor func incomingErrorSurvivesInitialLibraryLoadUntilDismissed() async {
        let importer = MockBookImporter()
        let vm = LibraryViewModel(persistence: MockLibraryPersistence(), importer: importer)
        let router = FileURLImportRouter(bookImporter: importer, reportUnknownExtension: { _ in
            vm.setError("Unsupported file")
        })
        let consumed = router.dispatch(URL(fileURLWithPath: "/tmp/incoming.invalidformat"))
        #expect(consumed)
        #expect(vm.errorMessage == "Unsupported file")
        await vm.loadBooks()
        #expect(vm.errorMessage == "Unsupported file")
        vm.clearError()
        #expect(vm.errorMessage == nil)
    }

    @Test @MainActor func incomingTextPersistsFromShareSheet() async throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let sandbox = root.appendingPathComponent("books")
        let source = root.appendingPathComponent("incoming.txt")
        let bytes = Data("A shared book \u{05D0}\u{05D1} \(UUID().uuidString)".utf8)
        try bytes.write(to: source)
        let container = try ModelContainer(
            for: Schema(SchemaV10.models),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        let writer = PersistenceActor(modelContainer: container)
        let importer = BookImporter(persistence: writer, sandboxBooksDirectory: sandbox)
        let router = FileURLImportRouter(bookImporter: importer, reportImportFailure: {
            Issue.record("Share Sheet import failed")
        })
        let consumed = router.dispatch(source)
        #expect(consumed)

        // The router starts an asynchronous task. Read through a separate model context.
        let reader = PersistenceActor(modelContainer: container)
        var books = try await reader.fetchAllLibraryBooks()
        let deadline = ContinuousClock.now + .seconds(10)
        while books.isEmpty && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
            books = try await reader.fetchAllLibraryBooks()
        }
        #expect(books.count == 1)
        let book = try #require(books.first)
        let record = try await reader.findBook(byFingerprintKey: book.fingerprintKey)
        #expect(record?.provenance.source == .shareSheet)
        let copies = try files.contentsOfDirectory(at: sandbox, includingPropertiesForKeys: nil)
        #expect(copies.count == 1)
        let copy = try #require(copies.first)
        let stored = try Data(contentsOf: copy)
        #expect(stored == bytes)
    }

    // MARK: - Happy Path

    @Test @MainActor func importSingleFileReloadsBooks() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        // Seed library so loadBooks returns something after import
        await mockPersistence.seed(.stub(title: "Imported Book"))

        let url = URL(fileURLWithPath: "/tmp/test.txt")
        await vm.importFiles([url])

        // Importer was called
        let urls = await mockImporter.importedURLs
        #expect(urls.count == 1)
        #expect(urls.first == url)

        // Books were reloaded
        #expect(vm.books.count == 1)
        #expect(vm.books.first?.title == "Imported Book")
        #expect(vm.errorMessage == nil)
    }

    @Test @MainActor func importMultipleFilesProcessesAll() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        let urls = [
            URL(fileURLWithPath: "/tmp/book1.txt"),
            URL(fileURLWithPath: "/tmp/book2.epub"),
            URL(fileURLWithPath: "/tmp/book3.pdf"),
        ]
        await vm.importFiles(urls)

        let importedURLs = await mockImporter.importedURLs
        #expect(importedURLs.count == 3)
        // Verify order is preserved (sequential processing)
        #expect(importedURLs == urls)
    }

    // MARK: - Error Handling

    @Test @MainActor func importFailureSetsErrorMessage() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        await mockImporter.setDefaultError(ImportError.unsupportedFormat("docx"))
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        let url = URL(fileURLWithPath: "/tmp/test.docx")
        await vm.importFiles([url])

        // Error message should be the sanitized ImportError userMessage
        #expect(vm.errorMessage == ImportError.unsupportedFormat("docx").userMessage)
    }

    @Test @MainActor func importNonImportErrorGetsSanitized() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        await mockImporter.setDefaultError(PersistenceError.recordNotFound("some-key"))
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        let url = URL(fileURLWithPath: "/tmp/test.txt")
        await vm.importFiles([url])

        // PersistenceError is sanitized by ErrorMessageAuditor
        #expect(vm.errorMessage == "The requested item could not be found.")
    }

    // MARK: - Partial Failure

    @Test @MainActor func partialFailureImportsSuccessfulAndSetsError() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()

        let failURL = URL(fileURLWithPath: "/tmp/bad.docx")
        await mockImporter.setError(ImportError.unsupportedFormat("docx"), for: failURL)

        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        // Seed library so loadBooks returns books
        await mockPersistence.seed(.stub(title: "Good Book"))

        let successURL = URL(fileURLWithPath: "/tmp/good.txt")
        await vm.importFiles([successURL, failURL])

        // Both were attempted
        let importedURLs = await mockImporter.importedURLs
        #expect(importedURLs.count == 2)

        // Books were reloaded (the successful import was persisted)
        #expect(vm.books.count == 1)

        // Error message is set for the failed one
        #expect(vm.errorMessage != nil)
        #expect(vm.errorMessage == ImportError.unsupportedFormat("docx").userMessage)
    }

    // MARK: - Empty Input

    @Test @MainActor func importEmptyURLListIsNoOp() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        await vm.importFiles([])

        // No imports attempted
        let urls = await mockImporter.importedURLs
        #expect(urls.isEmpty)

        // No error
        #expect(vm.errorMessage == nil)

        // Books not loaded (no need to reload if nothing imported)
        #expect(vm.books.isEmpty)
    }

    // MARK: - Import Source

    @Test @MainActor func importUsesFilesAppSource() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        let url = URL(fileURLWithPath: "/tmp/test.txt")
        await vm.importFiles([url])

        let urls = await mockImporter.importedURLs
        #expect(urls.count == 1)

        let sources = await mockImporter.importedSources
        #expect(sources.count == 1)
        #expect(sources.first == .filesApp)
    }

    // MARK: - Reloads After All Imports

    @Test @MainActor func reloadsOnceAfterAllImports() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        // Seed 2 books so after reload we see them
        await mockPersistence.seedMany([
            .stub(fingerprintKey: "k1", title: "Book A"),
            .stub(fingerprintKey: "k2", title: "Book B"),
        ])

        let urls = [
            URL(fileURLWithPath: "/tmp/a.txt"),
            URL(fileURLWithPath: "/tmp/b.txt"),
        ]
        await vm.importFiles(urls)

        // After import, loadBooks was called and books are populated
        #expect(vm.books.count == 2)

        // Verify fetchAllLibraryBooks was called exactly once (not per-URL)
        let fetchCount = await mockPersistence.fetchCallCount
        #expect(fetchCount == 1)
    }

    // MARK: - Multiple Errors Show First Error

    @Test @MainActor func multipleFailuresShowsFirstError() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()

        let url1 = URL(fileURLWithPath: "/tmp/bad1.docx")
        let url2 = URL(fileURLWithPath: "/tmp/bad2.xyz")
        await mockImporter.setError(ImportError.unsupportedFormat("docx"), for: url1)
        await mockImporter.setError(ImportError.fileNotReadable("missing"), for: url2)

        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)
        await vm.importFiles([url1, url2])

        // Error message should be the first error (unsupportedFormat for url1)
        #expect(vm.errorMessage == ImportError.unsupportedFormat("docx").userMessage)
    }

    // MARK: - ViewModel without Importer

    @Test @MainActor func viewModelWorksWithoutImporter() async {
        // The init should still work without passing an importer (backward compat)
        let mockPersistence = MockLibraryPersistence()
        let vm = LibraryViewModel(persistence: mockPersistence)

        // Should not crash, importFiles is a no-op without importer
        await vm.importFiles([URL(fileURLWithPath: "/tmp/test.txt")])
        #expect(vm.errorMessage == nil)
    }

    // MARK: - Cancellation

    @Test @MainActor func cancellationErrorNotSurfacedToUser() async {
        let mockPersistence = MockLibraryPersistence()
        let mockImporter = MockBookImporter()
        await mockImporter.setDefaultError(CancellationError())
        let vm = LibraryViewModel(persistence: mockPersistence, importer: mockImporter)

        let url = URL(fileURLWithPath: "/tmp/test.txt")
        await vm.importFiles([url])

        // CancellationError should not produce a user-facing error
        #expect(vm.errorMessage == nil)
    }
}
