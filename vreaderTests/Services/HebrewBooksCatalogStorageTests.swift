import Foundation
import SQLite3
import XCTest
@testable import vreader

final class HebrewBooksCatalogStorageTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HebrewBooksStorage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws {
        if let root { try FileManager.default.removeItem(at: root) }
    }
    private func catalog(_ spelling: String) -> URL {
        root.appendingPathComponent(spelling, isDirectory: true)
            .appendingPathComponent("HomeSource", isDirectory: true)
            .appendingPathComponent("HebrewBooks", isDirectory: true)
    }
    func testNewCatalogRetainsLegacyPathWithoutCreatingDirectories() throws {
        let selected = try HebrewBooksCatalogStorage.directory(in: root)
        XCTAssertEqual(selected.path, catalog("VReader").path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: selected.path))
    }
    func testMissingApplicationSupportRetainsLegacyPath() throws {
        let missing = root.appendingPathComponent("Application Support", isDirectory: true)
        let selected = try HebrewBooksCatalogStorage.directory(in: missing)
        XCTAssertEqual(selected.path, missing.appendingPathComponent("VReader/HomeSource/HebrewBooks").path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
    }
    func testExactLegacyDirectoryIsPreserved() throws {
        try FileManager.default.createDirectory(at: catalog("VReader"), withIntermediateDirectories: true)
        XCTAssertEqual(try HebrewBooksCatalogStorage.directory(in: root).path, catalog("VReader").path)
    }
    func testLowercaseExistingDirectoryKeepsActualSpelling() throws {
        try FileManager.default.createDirectory(at: root.appendingPathComponent("vreader"), withIntermediateDirectories: true)
        XCTAssertEqual(try HebrewBooksCatalogStorage.directory(in: root).path, catalog("vreader").path)
    }
    func testLowercaseExistingCatalogIsReusedWithoutMutatingItsBytes() throws {
        let directory = catalog("vreader")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let database = directory.appendingPathComponent(HebrewBooksCatalogStorage.databaseName)
        let original = Data("unchanged path-resolution fixture".utf8)
        try original.write(to: database)
        let selected = try HebrewBooksCatalogStorage.directory(in: root)
        XCTAssertEqual(selected.path, directory.path)
        XCTAssertEqual(try Data(contentsOf: selected.appendingPathComponent(HebrewBooksCatalogStorage.databaseName)), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["vreader"])
    }
    func testMixedCaseDirectoryKeepsActualSpelling() throws {
        try FileManager.default.createDirectory(at: catalog("vReAdEr"), withIntermediateDirectories: true)
        XCTAssertEqual(try HebrewBooksCatalogStorage.directory(in: root).path, catalog("vReAdEr").path)
    }
    func testUnrelatedDirectoryIsNotSelected() throws {
        try FileManager.default.createDirectory(at: root.appendingPathComponent("OtherReader"), withIntermediateDirectories: true)
        XCTAssertEqual(try HebrewBooksCatalogStorage.directory(in: root).path, catalog("VReader").path)
    }
    func testMatchingRegularFileSurfacesCollision() throws {
        try Data("keep this file".utf8).write(to: root.appendingPathComponent("vreader"))
        XCTAssertThrowsError(try HebrewBooksCatalogStorage.directory(in: root))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("vreader")), Data("keep this file".utf8))
    }
}


/// Real SQLite fixtures for the catalog schema and production repair decision.
/// These tests do not contact GitHub or HebrewBooks.
final class HebrewBooksCatalogDatabaseTests: XCTestCase {
    private var root: URL!

    private static let requiredColumns: [(name: String, type: String)] = [
        ("id_book", "INTEGER"),
        ("title", "TEXT"),
        ("author", "TEXT"),
        ("printing_place", "TEXT"),
        ("printing_year", "TEXT"),
        ("pub_date", "TEXT"),
        ("tags", "TEXT")
    ]

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HebrewBooksDatabase-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try FileManager.default.removeItem(at: root) }
    }

    func testCompleteBrowseSchemaIsUsableWithoutMutatingItsBytes() throws {
        let database = try makeCatalog(named: "complete", withRow: true)
        let original = try Data(contentsOf: database)

        XCTAssertNoThrow(try HebrewBooksCatalogService.validateDatabase(at: database))
        XCTAssertTrue(HebrewBooksCatalogService.isUsableDatabase(at: database))
        XCTAssertEqual(try Data(contentsOf: database), original)
    }

    func testEmptyCatalogWithCompleteBrowseSchemaIsUsable() throws {
        let database = try makeCatalog(named: "empty")
        let original = try Data(contentsOf: database)

        XCTAssertNoThrow(try HebrewBooksCatalogService.validateDatabase(at: database))
        XCTAssertTrue(HebrewBooksCatalogService.isUsableDatabase(at: database))
        XCTAssertFalse(HebrewBooksCatalogService.shouldInstallCatalog(
            at: database,
            cachedReleaseTag: "v1",
            releaseTag: "v1"
        ))
        XCTAssertEqual(try Data(contentsOf: database), original)
    }

    func testEachRequiredBrowseColumnMustExistBeforeInstallation() throws {
        for column in Self.requiredColumns {
            let database = try makeCatalog(
                named: "missing-\(column.name)",
                omitting: column.name
            )
            try assertRejectedForSameTagRepair(database)
        }
    }

    func testMalformedCatalogRequiresSameTagRepairWithoutChangingBytes() throws {
        let valid = try makeCatalog(named: "valid-for-truncation", withRow: true)
        let validBytes = try Data(contentsOf: valid)
        let malformed: [(String, Data)] = [
            ("non-sqlite", Data("not a SQLite catalog".utf8)),
            ("header-only", Data("SQLite format 3\0".utf8)),
            ("truncated", Data(validBytes.prefix(64)))
        ]

        for (name, bytes) in malformed {
            let database = root.appendingPathComponent(name).appendingPathExtension("db")
            try bytes.write(to: database)
            try assertRejectedForSameTagRepair(database)
        }
    }

    func testSameReleaseTagSkipsOnlyAUsableCatalog() throws {
        let database = try makeCatalog(named: "same-tag", withRow: true)
        let original = try Data(contentsOf: database)

        XCTAssertFalse(HebrewBooksCatalogService.shouldInstallCatalog(
            at: database,
            cachedReleaseTag: "v1",
            releaseTag: "v1"
        ))
        XCTAssertTrue(HebrewBooksCatalogService.shouldInstallCatalog(
            at: database,
            cachedReleaseTag: "v1",
            releaseTag: "v2"
        ))
        XCTAssertTrue(HebrewBooksCatalogService.shouldInstallCatalog(
            at: database,
            cachedReleaseTag: nil,
            releaseTag: "v1"
        ))

        let missing = root.appendingPathComponent("missing.db")
        XCTAssertFalse(HebrewBooksCatalogService.isUsableDatabase(at: missing))
        XCTAssertTrue(HebrewBooksCatalogService.shouldInstallCatalog(
            at: missing,
            cachedReleaseTag: "v1",
            releaseTag: "v1"
        ))
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
        XCTAssertEqual(try Data(contentsOf: database), original)
    }

    func testUnrelatedSQLiteTableDoesNotCountAsInstalledCatalog() throws {
        let database = try makeSQLite(
            named: "unrelated",
            sql: "CREATE TABLE unrelated (id_book INTEGER, title TEXT)"
        )
        try assertRejectedForSameTagRepair(database)
    }

    private func assertRejectedForSameTagRepair(
        _ database: URL,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let original = try Data(contentsOf: database)
        XCTAssertThrowsError(
            try HebrewBooksCatalogService.validateDatabase(at: database),
            file: file,
            line: line
        )
        XCTAssertFalse(
            HebrewBooksCatalogService.isUsableDatabase(at: database),
            file: file,
            line: line
        )
        XCTAssertTrue(
            HebrewBooksCatalogService.shouldInstallCatalog(
                at: database,
                cachedReleaseTag: "v1",
                releaseTag: "v1"
            ),
            file: file,
            line: line
        )
        XCTAssertEqual(try Data(contentsOf: database), original, file: file, line: line)
    }

    private func makeCatalog(
        named name: String,
        omitting missingColumn: String? = nil,
        withRow: Bool = false
    ) throws -> URL {
        let columns = Self.requiredColumns
            .filter { $0.name != missingColumn }
            .map { "\($0.name) \($0.type)" }
            .joined(separator: ", ")
        var sql = "CREATE TABLE hebrew_books (\(columns));"
        if withRow {
            sql += """
            INSERT INTO hebrew_books
            (id_book, title, author, printing_place, printing_year, pub_date, tags)
            VALUES (1, 'ספר בדיקה', 'מחבר', 'ירושלים', '5786', '2026', '[]');
            """
        }
        return try makeSQLite(named: name, sql: sql)
    }

    private func makeSQLite(named name: String, sql: String) throws -> URL {
        let url = root.appendingPathComponent(name).appendingPathExtension("db")
        var database: OpaquePointer?
        guard sqlite3_open_v2(
            url.path,
            &database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE,
            nil
        ) == SQLITE_OK, let database else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) }
                ?? "Could not open SQLite fixture."
            if let database { sqlite3_close(database) }
            throw FixtureError.sqlite(message)
        }
        defer { sqlite3_close(database) }

        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
            throw FixtureError.sqlite(String(cString: sqlite3_errmsg(database)))
        }
        return url
    }

    private enum FixtureError: Error {
        case sqlite(String)
    }
}
