import Foundation
import NookReaderUI
import SwiftUI
import Testing
import UIKit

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

/// The subscriptions page is pushed by the host, which hands it a closure. A page that is
/// drawn again for each new closure updates its toolbar, which makes the stack build the
/// page again: over 100 times a second, with the main thread never idle.
@Suite("Article subscriptions page")
@MainActor
struct ArticleSubscriptionsPageTests {
    private struct Host: View {
        let onDraw: () -> Void

        var body: some View {
            NavigationStack {
                Text(verbatim: "Sources").navigationDestination(isPresented: .constant(true)) {
                    // The page asks for its rows' destinations each time it is drawn.
                    RSSListView { page in
                        onDraw()
                        return page
                    }
                }
            }
        }
    }

    @Test func pushedPageComesToRest() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        var draws = 0
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Host { draws += 1 })
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // Unfixed, the page kept the main thread to itself: this sleep returned after 222
        // seconds and 78,084 draws. So the count from the start is what tells.
        try await Task.sleep(for: .seconds(3))
        #expect(draws > 0, "The page must have been drawn")
        #expect(draws < 500, "The page is drawn without end: \(draws) times")
    }
}
