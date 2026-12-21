import Foundation
import NookReaderUI
import SwiftUI
import Testing

/// NetNewsWire is hidden until its original interface is mounted. A device that
/// had chosen it must open Yuedu and keep the choice for later.
@Suite("Article interface choice")
@MainActor
struct ArticleInterfaceTests {
    @Test func pickerOffersYueduAndNook() {
        #expect(ArticleInterface.available == [.yuedu, .nook])
    }

    @Test func storedNetNewsWireOpensYueduAndStaysStored() throws {
        let suite = "ArticleInterfaceTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("netNewsWire", forKey: ArticleInterface.storageKey)

        let stored = AppStorage(wrappedValue: ArticleInterface.nook, ArticleInterface.storageKey, store: defaults)
        #expect(stored.wrappedValue == .netNewsWire)
        #expect(stored.wrappedValue.presented == .yuedu)
        #expect(defaults.string(forKey: ArticleInterface.storageKey) == "netNewsWire")
    }

    @Test func offeredChoicesOpenThemselves() {
        for choice in ArticleInterface.available {
            #expect(ArticleInterface(rawValue: choice.rawValue) == choice)
            #expect(choice.presented == choice)
        }
    }
}
