import Foundation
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
