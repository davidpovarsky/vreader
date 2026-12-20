import AppIntents
import Foundation
import XCTest
@testable import vreader

@MainActor
final class AsufaTransferTests: XCTestCase {
    func testOneShotRTLAndCrossAccount() async throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let transfer = AsufaTransfer(defaults: defaults)
        do {
            _ = try await transfer.publish(.text("private"))
            XCTFail("opt-in required")
        } catch AsufaTransfer.Refusal.disabled {}
        defaults.set(true, forKey: AsufaTransfer.key)
        let text = "  ספר א׳\r\nשורה\u{200F}  "
        let (id, url) = try await transfer.publish(.text(text))
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.last?.value, id.uuidString)
        XCTAssertThrowsError(try transfer.claim(UUID().uuidString))
        XCTAssertEqual(try transfer.claim(id.uuidString).text.map { Array($0.utf8) }, Array(text.utf8))
        XCTAssertThrowsError(try transfer.claim(id.uuidString))
        let (other, _) = try await transfer.publish(.text(text))
        defaults.removeObject(forKey: NavonNamespace.key)
        XCTAssertThrowsError(try transfer.claim(other.uuidString))
    }

    func testCancellationExpiryAndDisable() async throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        defaults.set(true, forKey: AsufaTransfer.key)
        let transfer = AsufaTransfer(defaults: defaults)
        let (first, _) = try await transfer.publish(.text("test"))
        transfer.revoke(first)
        XCTAssertThrowsError(try transfer.claim(first.uuidString))
        let (expired, _) = try await transfer.publish(.text("test"), now: .now - .seconds(95))
        XCTAssertThrowsError(try transfer.claim(expired.uuidString))
        let (disabled, _) = try await transfer.publish(.text("test"))
        defaults.set(false, forKey: AsufaTransfer.key)
        XCTAssertThrowsError(try transfer.claim(disabled.uuidString))
    }

    func testDocumentSnapshot() async throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        defaults.set(true, forKey: AsufaTransfer.key)
        let url = FileManager.default.temporaryDirectory.appending(path: key + ".txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = Data("בדיקה".utf8)
        try bytes.write(to: url)
        let transfer = AsufaTransfer(defaults: defaults)
        let (id, _) = try await transfer.publish(.document(url))
        try Data("changed".utf8).write(to: url)
        let output = try transfer.claim(id.uuidString)
        XCTAssertEqual(output.document?.data, bytes)
        XCTAssertNil(output.text)
    }
}
